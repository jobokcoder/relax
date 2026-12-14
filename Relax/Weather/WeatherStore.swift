import AppKit
import CoreLocation
import Foundation

/// 지금 날씨 한 번 읽은 값
struct WeatherNow: Codable, Equatable {
    let temperature: Double
    let high: Double
    let low: Double
    /// WMO 날씨 코드(Open-Meteo)
    let code: Int
    let isDay: Bool
    /// 오늘 비 · 눈 올 확률(%)
    let rainChance: Int?
    let fetched: Date

    var symbol: String { WeatherNow.symbol(code: code, isDay: isDay) }
    var summary: String { WeatherNow.summary(code: code) }

    /// WMO 코드 → SF Symbol
    nonisolated static func symbol(code: Int, isDay: Bool) -> String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 61, 63, 66, 80, 81: "cloud.rain.fill"
        case 65, 67, 82: "cloud.heavyrain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }

    /// WMO 코드 → 한 단어
    nonisolated static func summary(code: Int) -> String {
        switch code {
        case 0: L("맑음")
        case 1: L("대체로 맑음")
        case 2: L("구름 조금")
        case 3: L("흐림")
        case 45, 48: L("안개")
        case 51...57: L("이슬비")
        case 61, 63, 66, 80, 81: L("비")
        case 65, 67, 82: L("많은 비")
        case 71...77, 85, 86: L("눈")
        case 95...99: L("뇌우")
        default: L("흐림")
        }
    }

    /// Open-Meteo `forecast` 응답 읽기
    nonisolated static func parse(_ data: Data, fetched: Date = Date()) -> WeatherNow? {
        struct Response: Decodable {
            struct Current: Decodable {
                let temperature_2m: Double
                let weather_code: Int
                let is_day: Int
            }
            struct Daily: Decodable {
                let temperature_2m_max: [Double?]
                let temperature_2m_min: [Double?]
                let precipitation_probability_max: [Int?]?
            }
            let current: Current
            let daily: Daily
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        let current = response.current
        return WeatherNow(
            temperature: current.temperature_2m,
            high: response.daily.temperature_2m_max.first.flatMap { $0 } ?? current.temperature_2m,
            low: response.daily.temperature_2m_min.first.flatMap { $0 } ?? current.temperature_2m,
            code: current.weather_code,
            isDay: current.is_day == 1,
            rainChance: response.daily.precipitation_probability_max?.first.flatMap { $0 },
            fetched: fetched
        )
    }

    /// 요청 주소. 위치는 소수점 둘째 자리(약 1km)로 줄여서 보낸다(사용자 선택 2026-12-05: Open-Meteo + 내 위치).
    nonisolated static func requestURL(latitude: Double, longitude: Double) -> URL? {
        var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        parts?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1"),
        ]
        return parts?.url
    }
}

/// 홈 날짜 카드의 날씨. 위치(대략) → Open-Meteo, 30분마다 새로 읽는다. 마지막 값은 저장해 두고 바로 보여 준다.
@MainActor
final class WeatherStore: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = WeatherStore()

    enum Access { case notDetermined, granted, denied }

    @Published private(set) var weather: WeatherNow?
    @Published private(set) var access: Access = .notDetermined

    private let manager = CLLocationManager()
    private var loading = false
    private static let cacheKey = "weather.last"
    private static let refreshInterval: TimeInterval = 30 * 60

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        if let data = UserDefaults.standard.data(forKey: Self.cacheKey) {
            weather = try? JSONDecoder().decode(WeatherNow.self, from: data)
        }
        access = Self.access(manager.authorizationStatus)
        #if DEBUG
        // `-RelaxDebugWeather 51`: 화면 확인용 가짜 날씨(코드 51, 9°, 9° / 3°). 위치 · 네트워크를 쓰지 않는다.
        let code = UserDefaults.standard.integer(forKey: "RelaxDebugWeather")
        if UserDefaults.standard.object(forKey: "RelaxDebugWeather") != nil {
            weather = WeatherNow(temperature: 9.2, high: 9.2, low: -3.2, code: code, isDay: true, rainChance: 60, fetched: .distantFuture)
            access = .granted
            debugFake = true
        }
        #endif
    }

    private var debugFake = false

    private static func access(_ status: CLAuthorizationStatus) -> Access {
        switch status {
        case .notDetermined: .notDetermined
        case .authorizedAlways, .authorizedWhenInUse: .granted
        default: .denied
        }
    }

    /// 화면에 보일 때 부른다: 권한을 처음 묻거나, 오래된 값이면 새로 읽는다.
    func refreshIfNeeded() {
        // 설정에서 날씨를 끄면 위치도 묻지 않고 읽지도 않는다.
        guard !debugFake, WeatherSetting.isEnabled else { return }
        switch access {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .granted:
            if let weather, Date().timeIntervalSince(weather.fetched) < Self.refreshInterval { return }
            guard !loading else { return }
            loading = true
            manager.requestLocation()
        case .denied:
            break
        }
    }

    func openLocationSettings() {
        if access == .notDetermined {
            manager.requestWhenInUseAuthorization()
            return
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.access = Self.access(status)
            if self.access == .granted { self.refreshIfNeeded() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let coordinate = location.coordinate
        Task { @MainActor in await self.fetch(latitude: coordinate.latitude, longitude: coordinate.longitude) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.loading = false }
    }

    private func fetch(latitude: Double, longitude: Double) async {
        defer { loading = false }
        guard let url = WeatherNow.requestURL(latitude: latitude, longitude: longitude),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let now = WeatherNow.parse(data) else { return }
        weather = now
        if let encoded = try? JSONEncoder().encode(now) {
            UserDefaults.standard.set(encoded, forKey: Self.cacheKey)
        }
    }
}
