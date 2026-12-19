require 'xcodeproj'
name = 'SecurityWorkspace'
p = Xcodeproj::Project.new(name + '.xcodeproj')
t = p.new_target(:application, name, :osx, '26.0')
%w[Core App].each do |folder|
  g = p.main_group.new_group(folder, folder)
  Dir.glob(folder+'/*.swift').sort.each { |f| t.source_build_phase.add_file_reference(g.new_file(File.basename(f))) }
end
t.resources_build_phase.add_file_reference(p.main_group.new_file("Resources/AppIcon.icns"))
t.resources_build_phase.add_file_reference(p.main_group.new_file("Resources/ThirdParty.txt"))
{'SwiftTerm-1.99.6'=>'SwiftTerm'}.each do |folder,product|
  pkg = p.new(Xcodeproj::Project::Object::XCLocalSwiftPackageReference)
  pkg.relative_path = ".build/vendor/#{folder}"
  p.root_object.package_references << pkg
  dep = p.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  dep.product_name = product
  t.package_product_dependencies << dep
  bf = p.new(Xcodeproj::Project::Object::PBXBuildFile)
  bf.product_ref = dep
  t.frameworks_build_phase.files << bf
end
p.root_object.attributes['TargetAttributes'] = { t.uuid => {'ProvisioningStyle'=>'Automatic'}}
t.build_configurations.each do |c|
  c.build_settings.merge!({
    'SWIFT_VERSION'=>'5.0', 'SWIFT_STRICT_CONCURRENCY'=>'targeted',
    'MACOSX_DEPLOYMENT_TARGET'=>'26.0','PRODUCT_NAME'=>'Security Workspace',
    'PRODUCT_BUNDLE_IDENTIFIER'=>'org.securityworkspace.local','INFOPLIST_FILE'=>'Resources/Info.plist',
    'CODE_SIGN_STYLE'=>'Automatic',
    'CODE_SIGN_IDENTITY'=>'Apple Development', 'CODE_SIGN_ENTITLEMENTS'=>'Resources/Workspace.entitlements',
    'ARCHS'=>'arm64', 'ENABLE_HARDENED_RUNTIME'=>'YES','ENABLE_APP_SANDBOX'=>'NO','SWIFT_EMIT_LOC_STRINGS'=>'NO',
    'LD_RUNPATH_SEARCH_PATHS'=>'$(inherited) @executable_path/../Frameworks'
  })
end
p.save
scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(t,nil)
scheme.save_as(p.path,name,true)
