// Current weather from Open-Meteo (no key). The place comes from
// Settings.location, or is looked up once from the system time zone's city.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs

Singleton {
    id: root

    property bool ready: false
    property real temp: 0
    property real high: 0
    property real low: 0
    property int code: -1
    property bool isDay: true
    // next hours: [{ time (ms), temp, code, isDay }]; days: [{ date (ms), high, low, code, rain }]
    property var hourly: []
    property var hours: []      // the same for every hour of the 7 days
    property var daily: []
    readonly property string place: Settings.location && Settings.location.name ? Settings.location.name : ""

    readonly property int icon: iconFor(code, isDay)
    readonly property string condition: describe(code)

    // Font Awesome glyph for a WMO weather code
    function iconFor(c: int, day: bool): int {
        if (c < 0) return 0xf0c2;                       // cloud
        if (c === 0 || c === 1) return day ? 0xf185 : 0xf186;   // sun / moon
        if (c === 2) return day ? 0xf6c4 : 0xf6c3;      // cloud-sun / cloud-moon
        if (c === 3) return 0xf0c2;                     // cloud
        if (c === 45 || c === 48) return 0xf75f;        // smog
        if (c >= 51 && c <= 67) return c >= 63 ? 0xf740 : 0xf73d;  // showers-heavy / rain
        if (c >= 71 && c <= 77) return 0xf2dc;          // snowflake
        if (c >= 80 && c <= 82) return 0xf740;
        if (c >= 85 && c <= 86) return 0xf2dc;
        if (c >= 95) return 0xf76c;                     // cloud-bolt
        return 0xf0c2;
    }

    function describe(c: int): string {
        if (c < 0) return "";
        if (c === 0) return "Clear";
        if (c === 1) return "Mostly clear";
        if (c === 2) return "Partly cloudy";
        if (c === 3) return "Cloudy";
        if (c === 45 || c === 48) return "Fog";
        if (c >= 51 && c <= 57) return "Drizzle";
        if (c >= 61 && c <= 67) return c >= 65 ? "Heavy rain" : "Rain";
        if (c >= 71 && c <= 77) return "Snow";
        if (c >= 80 && c <= 82) return "Showers";
        if (c >= 85 && c <= 86) return "Snow showers";
        if (c >= 95) return "Thunderstorm";
        return "";
    }

    function refresh(): void {
        const loc = Settings.location;
        if (loc && loc.latitude !== undefined)
            _forecast(loc);
        else
            tz.running = true;
    }

    function _get(url: string, cb: var): void {
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            if (xhr.status !== 200) {
                console.warn("weather: HTTP", xhr.status);
                return;
            }
            try {
                cb(JSON.parse(xhr.responseText));
            } catch (e) {
                console.warn("weather:", e);
            }
        };
        xhr.open("GET", url);
        xhr.send();
    }

    function _geocode(city: string): void {
        _get("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(city), j => {
            const r = j.results && j.results[0];
            if (!r)
                return console.warn("weather: no match for", city);
            Settings.location = { name: r.name, latitude: r.latitude, longitude: r.longitude };
            _forecast(Settings.location);
        });
    }

    function _forecast(loc: var): void {
        _get("https://api.open-meteo.com/v1/forecast?timezone=auto&forecast_days=7&timeformat=unixtime"
            + "&latitude=" + loc.latitude + "&longitude=" + loc.longitude
            + "&current=temperature_2m,weather_code,is_day"
            + "&hourly=temperature_2m,weather_code,is_day"
            + "&daily=temperature_2m_max,temperature_2m_min,weather_code,precipitation_probability_max", j => {
            temp = j.current.temperature_2m;
            code = j.current.weather_code;
            isDay = j.current.is_day === 1;
            high = j.daily.temperature_2m_max[0];
            low = j.daily.temperature_2m_min[0];
            const now = Date.now(), h = j.hourly;
            hours = h.time.map((t, i) => ({ time: t * 1000, temp: h.temperature_2m[i], code: h.weather_code[i], isDay: h.is_day[i] === 1 }));
            hourly = hours.filter(x => x.time > now - 1800000).slice(0, 6);
            const d = j.daily;
            daily = d.time.map((t, i) => ({ date: t * 1000, high: d.temperature_2m_max[i], low: d.temperature_2m_min[i], code: d.weather_code[i], rain: d.precipitation_probability_max[i] }));
            ready = true;
        });
    }

    Process {
        id: tz
        command: ["timedatectl", "show", "-p", "Timezone", "--value"]
        stdout: StdioCollector {
            onStreamFinished: {
                const city = text.trim().split("/").pop().replace(/_/g, " ");
                if (city)
                    root._geocode(city);
            }
        }
    }

    Timer {
        interval: 15 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
