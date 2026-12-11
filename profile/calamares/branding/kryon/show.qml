import QtQuick 2.0
import calamares.slideshow 1.0

Presentation {
    id: presentation

    function onActivate() { }
    function onLeave() { }

    Timer {
        interval: 15000
        running: presentation.activatedInCalamares
        repeat: true
        onTriggered: presentation.goToNextSlide()
    }

    Slide {
        Rectangle { anchors.fill: parent; color: "#0b1220" }
        Text {
            anchors.centerIn: parent
            width: parent.width * 0.8
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "#e6edf7"; font.pixelSize: 22
            text: "Welcome to Kryon Linux\n\nArch-based, OpenRC init, Hyprland desktop."
        }
    }
    Slide {
        Rectangle { anchors.fill: parent; color: "#0b1220" }
        Text {
            anchors.centerIn: parent
            width: parent.width * 0.8
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "#e6edf7"; font.pixelSize: 20
            text: "Secure by default\n\nnftables firewall, AppArmor and kernel hardening are enabled.\nServices are managed with OpenRC: rc-status / rc-service <name> restart"
        }
    }
    Slide {
        Rectangle { anchors.fill: parent; color: "#0b1220" }
        Text {
            anchors.centerIn: parent
            width: parent.width * 0.8
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "#e6edf7"; font.pixelSize: 20
            text: "Your colors follow your wallpaper\n\nSuper + W: wallpaper picker\nSuper + Shift + T: theme switcher"
        }
    }
}
