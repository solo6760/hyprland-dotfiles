import QtQuick
import QtQuick.Controls.Basic as Controls

Rectangle {
    id: root
    width: 1280
    height: 800
    color: "#000000"

    readonly property color foreground: "#f5f5f5"
    readonly property color muted: "#b6b6b6"
    readonly property color surface: "#161616"
    readonly property color edge: "#363636"
    readonly property string face: regularFont.status === FontLoader.Ready
                                   ? regularFont.name : "monospace"
    property date now: new Date()
    property bool authenticating: false

    FontLoader { id: regularFont; source: "JetBrainsMonoNerdFontMono-Regular.ttf" }
    FontLoader { source: "JetBrainsMonoNerdFontMono-Bold.ttf" }

    Timer {
        id: clockTimer
        interval: Math.max(1000, (60 - root.now.getSeconds()) * 1000 - root.now.getMilliseconds())
        repeat: false
        running: true
        onTriggered: {
            root.now = new Date()
            interval = Math.max(1000, (60 - root.now.getSeconds()) * 1000 - root.now.getMilliseconds())
            restart()
        }
    }

    Image {
        anchors.fill: parent
        source: config.background || "background.jpg"
        fillMode: Image.PreserveAspectCrop
        smooth: true
        // Decode at a smaller size, then interpolate for a subtle soft focus.
        readonly property real detail: Math.max(0.2, Math.min(1.0, Number(config.detail || "0.48")))
        sourceSize: Qt.size(Math.max(1, Math.round(width * detail)),
                            Math.max(1, Math.round(height * detail)))
    }

    Rectangle {
        anchors.fill: parent
        color: "#24000000"
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.min(180, parent.height / 3)
        gradient: Gradient {
            GradientStop { position: 0; color: "#00000000" }
            GradientStop { position: 1; color: "#c9000000" }
        }
    }

    function signIn() {
        if (authenticating || account.text.trim() === "" || session.currentIndex < 0)
            return
        authenticating = true
        feedback.text = "Signing in…"
        sddm.login(account.text.trim(), secret.text, session.currentIndex)
    }

    Connections {
        target: sddm

        function onLoginFailed() {
            root.authenticating = false
            secret.clear()
            feedback.text = "Sign-in failed. Try again."
            secret.forceActiveFocus()
        }

        function onLoginSucceeded() {
            secret.clear()
        }

        function onInformationMessage(message) {
            feedback.text = message
        }
    }

    component LoginField: Controls.TextField {
        height: 44
        leftPadding: 12
        rightPadding: 12
        font.family: root.face
        font.pixelSize: 13
        color: root.foreground
        placeholderTextColor: root.muted
        selectionColor: "#d0d0d0"
        selectedTextColor: "#000000"

        background: Rectangle {
            color: root.surface
            radius: 5
            border.color: parent.activeFocus ? root.muted : root.edge
        }
    }

    component GreeterButton: Controls.Button {
        id: button
        font.family: root.face
        font.pixelSize: 12
        contentItem: Text {
            text: button.text
            font: button.font
            color: button.highlighted ? "#000000" : root.foreground
            opacity: button.enabled ? 1 : 0.45
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
        }
        background: Rectangle {
            radius: 5
            border.color: button.activeFocus ? root.muted : root.edge
            color: button.highlighted ? (button.down ? "#b6b6b6" : "#eeeeee")
                                      : (button.hovered ? "#303030" : "#161616")
        }
    }

    Rectangle {
        id: loginCard
        anchors.centerIn: parent
        width: Math.min(360, root.width - 40)
        height: form.implicitHeight + 44
        color: "#ec0c0c0c"
        border.color: root.edge
        radius: 10

        Column {
            id: form
            anchors.centerIn: parent
            width: parent.width - 44
            spacing: 10

            Text {
                text: "Sign in"
                color: root.foreground
                font.family: root.face
                font.pixelSize: 20
                font.bold: true
            }

            LoginField {
                id: account
                width: parent.width
                placeholderText: "Username"
                Accessible.name: placeholderText
                text: userModel.lastUser
                onAccepted: secret.forceActiveFocus()
            }

            LoginField {
                id: secret
                width: parent.width
                placeholderText: "Password"
                Accessible.name: placeholderText
                echoMode: TextInput.Password
                onAccepted: root.signIn()
            }

            Controls.ComboBox {
                id: session
                width: parent.width
                height: 36
                model: sessionModel
                textRole: "name"
                currentIndex: sessionModel.lastIndex
                Accessible.name: "Desktop session"
                font.family: root.face
                font.pixelSize: 12
                palette.text: root.foreground
                palette.buttonText: root.foreground
                palette.window: root.surface
                palette.base: root.surface
                palette.button: root.surface
                palette.highlight: "#363636"
                palette.highlightedText: root.foreground

                background: Rectangle {
                    color: root.surface
                    radius: 5
                    border.color: session.activeFocus ? root.muted : root.edge
                }
            }

            GreeterButton {
                width: parent.width
                height: 40
                text: "Sign in"
                highlighted: true
                enabled: !root.authenticating && account.text.trim() !== "" && session.currentIndex >= 0
                onClicked: root.signIn()
            }

            Text {
                id: feedback
                width: parent.width
                visible: text !== ""
                color: "#f3b3b3"
                font.family: root.face
                font.pixelSize: 11
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                Accessible.role: Accessible.StaticText
            }
        }
    }

    Row {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 24
        spacing: 8

        GreeterButton {
            text: "Restart"
            width: 84
            height: 34
            visible: sddm.canReboot
            onClicked: sddm.reboot()
        }

        GreeterButton {
            text: "Shut down"
            width: 100
            height: 34
            visible: sddm.canPowerOff
            onClicked: sddm.powerOff()
        }
    }

    Column {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 28
        spacing: 1

        Text {
            width: parent.width
            text: Qt.formatTime(root.now, "h:mm AP")
            color: root.foreground
            font.family: root.face
            font.pixelSize: Math.max(28, Math.min(54, root.width / 22))
            font.bold: true
            horizontalAlignment: Text.AlignRight
        }

        Text {
            width: parent.width
            text: Qt.formatDate(root.now, "ddd, MMM d")
            color: root.muted
            font.family: root.face
            font.pixelSize: Math.max(12, Math.min(17, root.width / 70))
            horizontalAlignment: Text.AlignRight
        }

        width: Math.max(children[0].implicitWidth, children[1].implicitWidth)
    }

    Component.onCompleted: {
        if (account.text === "")
            account.forceActiveFocus()
        else
            secret.forceActiveFocus()
    }
}
