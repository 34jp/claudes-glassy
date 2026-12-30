import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common

// claudes-glassy: farbige Wettersymbole wie in Windows 11 (Microsoft Fluent Emoji, MIT)
Item {
    id: root
    property int implicitSize: 28
    readonly property string kind: {
        const k = Icons.getWeatherIcon(Weather.data.wCode) ?? "cloud";
        if (["snowing_heavy", "cloudy_snowing", "weather_hail"].includes(k)) return "snowing";
        const h = DateTime.clock.date.getHours();
        if (k === "clear_day" && (h < 6 || h >= 20)) return "clear_night";
        return ["clear_day", "partly_cloudy_day", "cloud", "foggy", "rainy", "snowing", "thunderstorm"].includes(k) ? k : "cloud";
    }
    implicitWidth: implicitSize
    implicitHeight: implicitSize
    Image {
        anchors.fill: parent
        source: Quickshell.shellPath(`assets/icons/weather-win/${root.kind}.png`)
        sourceSize: Qt.size(root.implicitSize * 2, root.implicitSize * 2)
        smooth: true
        mipmap: true
    }
}
