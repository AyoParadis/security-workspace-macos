import Testing

@testable import ReviewCore

struct DemoTests {
    @Test func playbackStopsOnServiceAndRestarts() {
        for cut in DemoCut.allCases {
            var timeline = DemoTimeline()
            timeline.select(cut)
            timeline.toggle()
            for chapter in cut.chapters {
                #expect(timeline.chapter == chapter)
                for _ in 0..<(timeline.seconds * 10) { timeline.advance() }
            }
            #expect(timeline.chapter == .service)
            #expect(timeline.finished && !timeline.playing)
            timeline.toggle()
            #expect(timeline.playing && timeline.chapter == .welcome && timeline.tick == 0)
        }
    }
    @Test func pauseSeekAndSubtitles() {
        var timeline = DemoTimeline()
        timeline.toggle()
        for _ in 0..<35 { timeline.advance() }
        timeline.toggle()
        timeline.advance()
        #expect(timeline.fraction == 0.5)
        timeline.setDuration(10)
        #expect(timeline.fraction == 0.5)
        timeline.jump(400)
        #expect(timeline.last)
        timeline.select(.tutorial)
        #expect(timeline.chapter == .welcome)
        #expect(timeline.subtitles.contains("00:02:40,000 --> 00:02:50,000"))
        #expect(timeline.subtitles.components(separatedBy: " --> ").count == DemoChapter.allCases.count + 1)
    }
}

extension DemoTests {
    @Test func sampleChecksChangesAndResetsOnlyTheFixture() {
        var sample = SampleProject()
        let initial = sample.source
        #expect(Inventory.sensitive(initial))
        sample.advance()
        #expect(sample.step == .found)
        #expect(sample.finding?.path == "weather.py")
        #expect(sample.finding?.line == 3)
        #expect(sample.finding?.evidence.contains("FAKE_WEATHER_KEY") == false)
        sample.advance()
        #expect(sample.step == .preview)
        #expect(sample.source == initial)
        sample.advance()
        #expect(sample.step == .applied)
        #expect(sample.source == "from os import environ\n\napi_key = environ[\"WEATHER_KEY\"]")
        #expect(!Inventory.sensitive(sample.source))
        sample.advance()
        #expect(sample.step == .verified)
        #expect(sample.finding == nil)
        sample.advance()
        #expect(sample.step == .ready)
        #expect(sample.source == initial)
    }
}
