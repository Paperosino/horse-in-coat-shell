pragma ComponentBehavior: Bound

import QtQuick
import Hyprstack
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Hyprstack.I18n
import qs.components.containers
import qs.components.misc
import qs.services
import qs.utils

Scope {
    id: pickerScope
    readonly property bool selecting:root.active

    function recordArea(sound: bool): void {
        if (!Recorder.busy && !ShellState.privateInput && !Onboarding.running)
            openPicker(false, false, false, sound ? "areaAudio" : "area");
    }

    function openPicker(frozen: bool, clipboardOnly: bool, recognize: bool, mode="ocr"): void {
        if (recognize && recognition.running) {
            Notifs.lastError = Tr.tr("Text recognition is already running");
            return;
        }
        if (root.active || clipboardCopy.pending)
            return;
        root.selection = null;
        root.sound = mode === "areaAudio";
        root.mode=mode;
        root.ocr = recognize;
        root.freeze = frozen;
        root.closing = false;
        root.capturing = false;
        root.clipboardOnly = clipboardOnly;
        root.activeAsync = true;
    }

    // The capture is already on disk. A clipboard failure must not discard
    // the editor request or claim that the clipboard contains the new PNG.
    Process {
        id: clipboardCopy

        property string imagePath
        property bool clipboardOnly
        property bool pending: false
        stdout: StdioCollector { id: copyOutput }

        function finish(copied: bool): void {
            if (!pending)
                return;
            pending = false;
            Notifs.screenshotTaken();
            const errors = [];
            if (!copied)
                errors.push(Tr.tr("Unable to copy the screenshot. Try copying it from the notification."));
            if (!clipboardOnly && !CUtils.execDetached(["pig-stump", "-f", imagePath])
                    && !CUtils.execDetached([`${Paths.home}/.local/bin/pig-stump`, "-f", imagePath]))
                errors.push(Tr.tr("Unable to open the screenshot editor. Install pig-stump and try again."));
            if (errors.length)
                Notifs.lastError = errors.join(" ");
            const message = copied ? [Tr.tr("Screenshot copied to clipboard"), ...errors] : errors;
            CUtils.execDetached(["notify-send", "-a", "hyprstack", "-i", "image-x-generic-symbolic",
                "-h", "string:image-path:" + imagePath, "-h", "boolean:x-hyprstack-screenshot:true",
                Tr.tr("Screenshot taken"), message.join(" ")]);
        }

        // FailedToStart does not emit exited. Defer so a normal exit wins.
        onRunningChanged: if (!running && pending) copyStartupFailure.restart()
        onExited: (code, status) => {
            copyStartupFailure.stop();
            let copied = false;
            if (code === 0 && status === 0) {
                try {
                    const result = JSON.parse(copyOutput.text);
                    copied = result.action === "copy" && result.path === imagePath;
                } catch (_) {}
            }
            finish(copied);
        }
    }

    Timer {
        id: copyStartupFailure
        interval: 0
        onTriggered: if (!clipboardCopy.running) clipboardCopy.finish(false)
    }

    Process {
        id: recognition
        property string mode
        onExited: (code, status) => {
            if (code === 0 && status === 0) {
                if (mode==="search" || mode==="upload") return;
                CUtils.execDetached(["notify-send", "-a", "hics", "-i", "edit-copy",
                    mode==="lens" ? Tr.tr("Image copied. Paste it in Google Lens with Ctrl+V.") :
                    mode==="qr" ? Tr.tr("QR code copied to clipboard") : Tr.tr("Text copied to clipboard")]);
                return;
            }
            Notifs.lastError = code===10 ? Tr.tr("Google Lens did not return results. Try Copy for Lens.")
                : code===9 ? Tr.tr("Unable to open the browser")
                : code===8 ? Tr.tr("This QR code contains binary data")
                : mode==="qr" && code===3 ? Tr.tr("No QR code found in the selection")
                : mode==="qr" && code===2 ? Tr.tr("Unable to read QR code")
                : code === 3 ? Tr.tr("No text found in the selection")
                : code === 4 ? Tr.tr("Select a smaller area for text recognition")
                : code === 5 ? Tr.tr("Unable to copy recognized text")
                : code === 6 ? Tr.tr("Text recognition timed out")
                : code === 7 ? Tr.tr("Text recognition is already running")
                : Tr.tr("Text recognition failed. Check Tesseract and its Russian and English language data.");
        }
    }

    CustomShortcut {
        name: "screenOcr"
        description: "Copy text from screen"
        onPressed: pickerScope.openPicker(true, true, true)
    }

    CustomShortcut {
        name:"screenQr"
        description:"Copy a QR code from the screen"
        onPressed:pickerScope.openPicker(true,true,true,"qr")
    }
    CustomShortcut {
        name:"screenSearch"
        description:"Circle to Search"
        onPressed:pickerScope.openPicker(true,true,true,"circle")
    }
    LazyLoader {
        id: root

        property string mode
        property Picker selection
        property bool sound
        function startRecording(): void {
            if (!selection || closing || Recorder.busy || ShellState.privateInput) return;
            const box = selection.recordingBox();
            if (!box) return;
            const args = ["-r", box];
            if (sound) args.push("-s");
            closing = true;
            capturing = true;
            activeAsync = false;
            Qt.callLater(() => {
                if (!ShellState.privateInput && !Onboarding.running && !Recorder.busy)
                    Recorder.start(args);
            });
        }
        property bool ocr
        property bool freeze
        property bool capturing
        property bool closing
        property bool clipboardOnly

        function completeCapture(path: string): void {
            if (ocr) {
                recognition.mode=mode;
                recognition.command = ["python3", Paths.toLocalFile(Qt.resolvedUrl("../../assets/ocr.py")), path,mode];
                recognition.running = true;
                return;
            }
            clipboardCopy.imagePath = path;
            clipboardCopy.clipboardOnly = clipboardOnly;
            clipboardCopy.command = ["python3", Notifs.imageHelper, "action", "copy", path, path];
            clipboardCopy.pending = true;
            clipboardCopy.running = true;
            if (!clipboardCopy.running) copyStartupFailure.restart();
        }

        Variants {
            model: Screens.screens

            StyledWindow {
                id: win

                required property ShellScreen modelData

                screen: modelData
                name: "area-picker"
                visible: picker.frameReady && !root.capturing
                Timer {
                    interval:5000
                    running:(!picker.frameReady || root.capturing) && !root.closing
                    onTriggered:{
                        Notifs.lastError=Tr.tr("Screen capture timed out");
                        root.activeAsync=false;
                    }
                }
                WlrLayershell.exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: root.closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
                mask: root.closing ? empty : null

                anchors.top: true
                anchors.bottom: true
                anchors.left: true
                anchors.right: true

                Region {
                    id: empty
                }

                Picker {
                    id:picker
                    loader: root
                    screen: win.modelData
                }
            }
        }
    }

    IpcHandler {
        function recordArea(): void { pickerScope.recordArea(false) }
        function recordAreaAudio(): void { pickerScope.recordArea(true) }
        function qr(): void { pickerScope.openPicker(true,true,true,"qr") }
        function search(): void { pickerScope.openPicker(true,true,true,"circle") }
        function ocr(): void { pickerScope.openPicker(true, true, true) }

        function open(): void {
            pickerScope.openPicker(false, false, false);
        }

        function openFreeze(): void {
            pickerScope.openPicker(true, false, false);
        }

        function openClip(): void {
            pickerScope.openPicker(false, true, false);
        }

        function openFreezeClip(): void {
            pickerScope.openPicker(true, true, false);
        }

        target: "picker"
    }

    CustomShortcut {

        name: "screenshot"
        description: "Open screenshot tool"
        onPressed: pickerScope.openPicker(false, false, false)
    }

    CustomShortcut {

        name: "screenshotFreeze"
        description: "Open screenshot tool (freeze mode)"
        onPressed: pickerScope.openPicker(true, false, false)
    }

    CustomShortcut {

        name: "screenshotClip"
        description: "Open screenshot tool (clipboard)"
        onPressed: pickerScope.openPicker(false, true, false)
    }

    CustomShortcut {

        name: "screenshotFreezeClip"
        description: "Open screenshot tool (freeze mode, clipboard)"
        onPressed: pickerScope.openPicker(true, true, false)
    }
}
