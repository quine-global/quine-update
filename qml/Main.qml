// quine-update's window (bin/quine-update is its backend,
// `backend` here): what update-check last found, the one thing to do about
// it, and uupd's progress and log while it runs.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard

Kirigami.ApplicationWindow {
    id: root

    readonly property var channelNames: ({ production: "Production", canary: "Canary" })
    // The channel the button offers: the one this computer isn't on.
    readonly property string otherChannel: backend.channel === "production" ? "canary" : "production"

    title: "System Update"
    width: Kirigami.Units.gridUnit * 30
    height: Kirigami.Units.gridUnit * 36
    minimumWidth: Kirigami.Units.gridUnit * 20
    minimumHeight: Kirigami.Units.gridUnit * 24
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.ToolBar

    Connections {
        target: backend
        function onNotify(text) { root.showPassiveNotification(text, "long") }
        function onDetailsReady(text) { detailsText.text = text; detailsDialog.open() }
        function onRaiseWindow() { root.show(); root.raise(); root.requestActivate() }
    }

    pageStack.initialPage: Kirigami.ScrollablePage {
        title: "System Update"

        actions: [
            Kirigami.Action {
                text: "Check for Updates"
                icon.name: "view-refresh"
                enabled: !backend.updating && !backend.checking
                onTriggered: backend.check()
            },
            Kirigami.Action {
                text: "Details"
                icon.name: "documentinfo"
                displayHint: Kirigami.DisplayHint.AlwaysHide
                onTriggered: backend.details()
            }
        ]

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: backend.problem !== ""
                type: Kirigami.MessageType.Warning
                text: backend.problem
                actions: Kirigami.Action {
                    visible: backend.needsSpace && backend.previousVersion !== "" && !backend.updating
                    text: "Remove Previous Version…"
                    icon.name: "edit-delete"
                    onTriggered: removePreviousDialog.open()
                }
            }

            // What's going on, big, with the one thing to do about it.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit
                spacing: Kirigami.Units.largeSpacing

                QQC2.BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: Kirigami.Units.iconSizes.enormous
                    implicitHeight: implicitWidth
                    visible: backend.checking && !backend.updating
                    running: visible
                }
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: Kirigami.Units.iconSizes.enormous
                    implicitHeight: implicitWidth
                    visible: !backend.checking || backend.updating
                    source: backend.updating ? "system-software-update"
                          : backend.state === "staged" ? "system-reboot-update"
                          : backend.state === "current" ? "update-none"
                          : "system-software-update"
                }
                Kirigami.Heading {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    level: 1
                    text: backend.switchingTo !== "" ? "Switching to " + root.channelNames[backend.switchingTo] + "…"
                        : backend.updating ? "Updating…"
                        : backend.checking ? "Checking for updates…"
                        : backend.state === "staged" && backend.channelPending
                            ? "Restart to finish switching to " + root.channelNames[backend.channel]
                        : backend.state === "staged" ? "Restart to finish updating"
                        : backend.state === "available" ? "An update is available"
                        : backend.state === "current" ? "Quine Linux is up to date"
                        : "Not checked yet"
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    opacity: 0.7
                    visible: text !== ""
                    text: backend.switchingTo !== "" ? "You can close this window: it keeps going."
                        : backend.updating ? "You can close this window: the update keeps going."
                        : backend.checking ? ""
                        : backend.state === "staged" ? "It's downloaded."
                        : backend.state === "available" && backend.newBuilt ? "Built " + backend.newBuilt + "."
                        : backend.state === "current" && backend.rejected
                            ? "A version this computer rolled back from isn't offered again."
                        : ""
                }
                // From and to, while there's somewhere to go.
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Kirigami.Units.largeSpacing
                    visible: backend.newVersion !== "" && !backend.checking && backend.switchingTo === ""
                             && (backend.updating || backend.state === "available" || backend.state === "staged")
                    ColumnLayout {
                        spacing: 0
                        QQC2.Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Now"
                            opacity: 0.7
                            font: Kirigami.Theme.smallFont
                        }
                        QQC2.Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: backend.currentVersion || "…"
                            font.bold: true
                        }
                    }
                    Kirigami.Icon {
                        source: "arrow-right"
                        implicitWidth: Kirigami.Units.iconSizes.small
                        implicitHeight: implicitWidth
                    }
                    ColumnLayout {
                        spacing: 0
                        QQC2.Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: backend.state === "staged" && !backend.updating ? "After restart" : "New"
                            opacity: 0.7
                            font: Kirigami.Theme.smallFont
                        }
                        QQC2.Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: backend.newVersion
                            font.bold: true
                        }
                    }
                }

                // How far uupd is through the whole run (system, then apps):
                // a moving bar until its log says how far.
                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 22
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    spacing: Kirigami.Units.smallSpacing
                    visible: backend.updating

                    RowLayout {
                        Layout.fillWidth: true
                        QQC2.ProgressBar {
                            Layout.fillWidth: true
                            from: 0
                            to: 1
                            indeterminate: backend.progress < 0
                            value: Math.max(backend.progress, 0)
                        }
                        QQC2.Label {
                            visible: backend.progress >= 0
                            text: Math.floor(backend.progress * 100) + "%"
                            font.features: { "tnum": 1 }
                            Layout.minimumWidth: Kirigami.Units.gridUnit * 2
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: backend.step || "Starting…"
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                        visible: text !== ""
                        text: backend.stepDetail
                    }
                }

                QQC2.Button {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !backend.updating && !backend.checking
                    highlighted: backend.state === "available" || backend.state === "staged"
                    icon.name: backend.state === "staged" ? "system-reboot"
                             : backend.state === "available" ? "system-software-update"
                             : "view-refresh"
                    text: backend.state === "staged" ? "Restart"
                        : backend.state === "available" ? "Update Now"
                        : "Check for Updates"
                    onClicked: {
                        if (backend.state === "staged") restartDialog.open()
                        else if (backend.state === "available") backend.updateNow()
                        else backend.check()
                    }
                }
                QQC2.Button {
                    // Up to date: uupd still updates Flatpak apps, Homebrew
                    // and distroboxes.
                    Layout.alignment: Qt.AlignHCenter
                    flat: true
                    visible: !backend.updating && !backend.checking
                             && backend.state !== "available" && backend.state !== "staged"
                    text: "Update Apps Now"
                    onClicked: backend.updateNow()
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.text: "Flatpak apps, Homebrew and distroboxes, and the system if there's a new version"
                }
            }

            FormCard.FormCard {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit

                FormCard.FormTextDelegate {
                    text: "This computer runs"
                    description: (backend.currentVersion || "…")
                                 + (backend.currentBuilt ? ", built " + backend.currentBuilt : "")
                }
                FormCard.FormDelegateSeparator {}
                FormCard.FormTextDelegate {
                    text: "Last checked"
                    description: backend.checked || "Not since this computer started"
                }
                FormCard.FormDelegateSeparator {}
                FormCard.FormTextDelegate {
                    text: "Channel"
                    description: backend.channel === "production" ? "Production: versions chosen from Canary for everyone"
                               : backend.channel === "canary" ? "Canary: every new version, as soon as it's built"
                               : backend.loaded ? "None: this computer doesn't follow Production or Canary"
                               : "…"
                    trailing: QQC2.Button {
                        visible: backend.loaded
                        enabled: !backend.updating && !backend.checking
                        text: "Switch to " + root.channelNames[root.otherChannel] + "…"
                        icon.name: "exchange-positions"
                        onClicked: {
                            channelDialog.target = root.otherChannel
                            channelDialog.open()
                        }
                    }
                }
                FormCard.FormDelegateSeparator { visible: rollbackRow.visible }
                FormCard.FormTextDelegate {
                    id: rollbackRow
                    visible: backend.previousVersion !== "" && !backend.updating
                    text: "Previous version"
                    description: backend.previousVersion
                    trailing: QQC2.Button {
                        text: "Roll Back…"
                        icon.name: "edit-undo"
                        onClicked: rollbackDialog.open()
                    }
                }
            }

            // uupd's log, while and after it runs.
            FormCard.FormHeader {
                visible: backend.log !== ""
                title: "Log"
            }
            QQC2.ScrollView {
                id: logView
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 12
                visible: backend.log !== ""
                QQC2.TextArea {
                    readOnly: true
                    wrapMode: Text.WrapAnywhere
                    font.family: "monospace"
                    text: backend.log
                    onTextChanged: cursorPosition = length
                }
            }
        }
    }

    Kirigami.PromptDialog {
        id: restartDialog
        title: "Restart now?"
        subtitle: "Quine Linux restarts into the new version. Open apps are asked to close first."
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: "Restart"
            icon.name: "system-reboot"
            onTriggered: { restartDialog.close(); backend.restart() }
        }
    }

    Kirigami.PromptDialog {
        id: channelDialog
        // Kept while it's open, whatever a refresh finds.
        property string target: "production"
        title: "Switch to " + root.channelNames[target] + "?"
        subtitle: (target === "production"
                   ? "Production gets a version only once it's been chosen from Canary, so it changes less often. "
                     + "Its newest version is usually older than the one this computer runs. "
                   : "Canary gets every new version as soon as it's built, before anyone has chosen it for Production. ")
                  + "The channel's newest version is downloaded now and starts at the next restart. "
                  + "Your files, apps and settings stay."
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: "Switch"
            icon.name: "exchange-positions"
            onTriggered: { channelDialog.close(); backend.switchChannel(channelDialog.target) }
        }
    }

    Kirigami.PromptDialog {
        id: rollbackDialog
        title: "Roll back and restart?"
        subtitle: "This computer goes back to version " + backend.previousVersion
                  + " and restarts now. The version you leave isn't installed again."
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: "Roll Back"
            icon.name: "edit-undo"
            onTriggered: { rollbackDialog.close(); backend.rollback() }
        }
    }

    Kirigami.PromptDialog {
        id: removePreviousDialog
        title: "Remove the previous version?"
        subtitle: "This frees the space version " + backend.previousVersion
                  + " takes, then tries the update again. Until that's installed, there's no version to roll back to."
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: "Remove and Update"
            icon.name: "edit-delete"
            onTriggered: { removePreviousDialog.close(); backend.removePrevious() }
        }
    }

    Kirigami.Dialog {
        id: detailsDialog
        title: "rpm-ostree status"
        preferredWidth: Kirigami.Units.gridUnit * 40
        preferredHeight: Kirigami.Units.gridUnit * 25
        standardButtons: Kirigami.Dialog.Close
        QQC2.TextArea {
            id: detailsText
            readOnly: true
            wrapMode: Text.NoWrap
            font.family: "monospace"
        }
    }
}
