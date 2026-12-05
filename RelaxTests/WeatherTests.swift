import XCTest
@testable import Relax

final class WeatherTests: XCTestCase {
    func testParseOpenMeteo() {
        let json = #"{"latitude":37.55,"longitude":127.0,"current":{"time":"2026-12-05T21:15","interval":900,"temperature_2m":9.2,"weather_code":51,"is_day":0},"daily":{"time":["2026-12-05"],"temperature_2m_max":[9.2],"temperature_2m_min":[3.2],"precipitation_probability_max":[100]}}"#
        let now = WeatherNow.parse(Data(json.utf8))
        XCTAssertEqual(now?.temperature, 9.2)
        XCTAssertEqual(now?.high, 9.2)
        XCTAssertEqual(now?.low, 3.2)
        XCTAssertEqual(now?.code, 51)
        XCTAssertEqual(now?.isDay, false)
        XCTAssertEqual(now?.rainChance, 100)
        XCTAssertEqual(now?.summary, "이슬비")
        XCTAssertNil(WeatherNow.parse(Data("{}".utf8)))
    }

    func testSymbols() {
        XCTAssertEqual(WeatherNow.symbol(code: 0, isDay: true), "sun.max.fill")
        XCTAssertEqual(WeatherNow.symbol(code: 0, isDay: false), "moon.stars.fill")
        XCTAssertEqual(WeatherNow.symbol(code: 73, isDay: true), "cloud.snow.fill")
        XCTAssertEqual(WeatherNow.symbol(code: 95, isDay: true), "cloud.bolt.rain.fill")
    }

    /// 위치는 소수점 둘째 자리까지만 보낸다.
    func testRequestRoundsLocation() {
        let url = WeatherNow.requestURL(latitude: 37.566535, longitude: 126.977969)?.absoluteString ?? ""
        XCTAssertTrue(url.contains("latitude=37.57"))
        XCTAssertTrue(url.contains("longitude=126.98"))
        XCTAssertFalse(url.contains("37.5665"))
    }
}
