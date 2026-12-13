pragma ComponentBehavior: Bound

import "RetryPolicy.js" as Retry
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import Hyprstack.Config
import Hyprstack.Services

Scope {
    id: root

    enum PamState {
        None,
        Error,
        MaxTries,
        Failed
    }

    required property WlSessionLock lock

    readonly property alias passwd: passwdObject
    readonly property alias fprint: fprintObject
    readonly property alias howdy: howdyObject

    property string lockMessage
    property int state
    property string buffer

    property int serviceFailures: 0
    readonly property bool coolingDown: passwordDelay.running
    property bool prompted: false
    property bool accepting: false
    Timer { id: passwordDelay }

    function submit(): void {
        if (!accepting || !lock.secure || passwdObject.active || coolingDown || state === Pam.MaxTries) return;
        prompted = false;
        passwdObject.start();
    }

    signal flashMsg

    function handleKey(event: KeyEvent): void {
        if (passwdObject.active)
            return;

        // Trigger howdy on enter while empty buffer
        if (howdyObject.canAttempt && !howdyObject.active && (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) && buffer.length === 0)
            return howdyObject.start(); // Gate on active so double enter still allows empty password

        if (state === Pam.MaxTries)
            return;

        // Abort howdy on pwd input
        if (howdyObject.active)
            howdyObject.abort();

        if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) {
            submit();
        } else if (event.key === Qt.Key_Backspace) {
            if (event.modifiers & Qt.ControlModifier) {
                buffer = "";
            } else {
                buffer = buffer.slice(0, -1);
            }
        } else if (/^[^\x00-\x1F\x7F-\x9F]+$/.test(event.text)) {
            // Allow anything except control characters
            buffer += event.text;
        }
    }

    function restartFprint(): void {
        fprintObject.reset();
        if (fprintObject.canAttempt)
            fprintObject.start();
        else
            fprintObject.abort();
    }

    function clearTransientState(): void {
        for (const obj of [root, fprintObject, howdyObject])
            if (obj.state !== Pam.MaxTries)
                obj.state = Pam.None;
    }

    PamContext {
        id: passwdObject

        config: Quickshell.env("HYPRSTACK_PAM_SERVICE") || "hyprlock"

        onMessageChanged: {
            if (message.startsWith("The account is locked"))
                root.lockMessage = message;
            else if (root.lockMessage && message.endsWith(" left to unlock)"))
                root.lockMessage += "\n" + message;
        }

        onResponseRequiredChanged: {
            if (!responseRequired)
                return;

            if (!root.accepting || !root.lock.secure) { abort(); return; }
            root.prompted = true;
            root.serviceFailures = 0;
            respond(root.buffer);
            root.buffer = "";
        }

        onCompleted: res => {
            if (!root.accepting || !root.lock.secure) return;
            if (res === PamResult.Success)
                return root.lock.unlock();

            root.clearTransientState();

            if (!root.prompted && (res === PamResult.Error || res === PamResult.Failed)) {
                // This UI starts PAM on Enter. Never replay a previous password.
                root.buffer = "";
                root.serviceFailures++;
                passwordDelay.interval = Retry.delay(root.serviceFailures);
                passwordDelay.restart();
            } else if (res === PamResult.Error)
                root.state = Pam.Error;
            else if (res === PamResult.MaxTries)
                root.state = Pam.MaxTries;
            else if (res === PamResult.Failed)
                root.state = Pam.Failed;

            root.flashMsg();
            pwdStateReset.restart();
        }
    }

    Timer {
        id: pwdStateReset

        interval: 4000
        onTriggered: {
            if (root.state !== Pam.MaxTries)
                root.state = Pam.None;
        }
    }

    ManualPamContext {
        id: fprintObject

        config: "fprint"
        availCommand: ["sh", "-c", "fprintd-list $USER"]
        retryOnFail: true
        enabled: GlobalConfig.lock.enableFprint
        maxTries: GlobalConfig.lock.maxFprintTries
        onAvailProcExited: root.restartFprint()
    }

    ManualPamContext {
        id: howdyObject

        config: "howdy"
        availCommand: ["sh", "-c", "command -v howdy"]
        enabled: GlobalConfig.lock.enableHowdy
        maxTries: GlobalConfig.lock.maxHowdyTries
    }

    Connections {
        function onResumed(): void {
            if (howdyObject.canAttempt && !howdyObject.active && GlobalConfig.lock.triggerHowdyOnWake)
                howdyObject.start();
        }

        target: SessionManager
    }

    Connections {
        function onSecureChanged(): void {
            root.accepting = root.lock.secure;
            passwordDelay.stop();
            root.serviceFailures = 0;
            root.buffer = "";
            if (root.lock.secure) {
                fprintObject.checkAvailable();
                howdyObject.checkAvailable();
                fprintObject.reset();
                howdyObject.reset();
                root.state = Pam.None;
                root.lockMessage = "";
            } else {
                fprintObject.abort();
                howdyObject.abort();
                passwdObject.abort();
            }
        }

        function onUnlock(): void {
            root.accepting = false;
            root.buffer = "";
            passwordDelay.stop();
            fprintObject.abort();
            howdyObject.abort();
            passwdObject.abort();
        }

        target: root.lock
    }

    Connections {
        function onEnableFprintChanged(): void {
            root.restartFprint();
        }

        function onEnableHowdyChanged(): void {
            if (!GlobalConfig.lock.enableHowdy && howdyObject.active)
                howdyObject.abort();
        }

        target: GlobalConfig.lock
    }

    component ManualPamContext: Scope {
        id: ctx

        required property bool enabled
        required property int maxTries
        property alias config: pam.config
        property alias availCommand: availProc.command
        property bool retryOnFail

        property bool available
        property int tries
        property int startupFailures: 0
        property double startedAt: 0
        readonly property bool unavailable: startupFailures >= 3
        property int errorTries
        property int state
        readonly property bool canAttempt: available && enabled && root.accepting && root.lock.secure && tries < maxTries && !errorRetry.running

        readonly property alias active: pam.active
        readonly property alias message: pam.message

        signal availProcExited(code: int)

        function checkAvailable(): void {
            availProc.running = true;
        }

        function start(): void {
            if (!canAttempt || pam.active) return;
            startedAt = Date.now();
            pam.start();
        }

        function abort(): void {
            errorRetry.stop();
            stateReset.stop();
            pam.abort();
        }

        function reset(): void {
            errorRetry.stop();
            stateReset.stop();
            startupFailures = 0;
            tries = 0;
            errorTries = 0;
            state = Pam.None;
        }

        PamContext {
            id: pam

            onCompleted: res => {
                if (!root.accepting || !root.lock.secure || !ctx.available || !ctx.enabled)
                    return;

                if (res === PamResult.Success)
                    return root.lock.unlock();

                if (ctx.retryOnFail && res === PamResult.Error
                        && Date.now() - ctx.startedAt < 1500) {
                    ctx.startupFailures++;
                    ctx.state = Pam.None;
                    errorRetry.interval = Retry.fingerprintDelay(ctx.startupFailures);
                    errorRetry.restart();
                    return;
                }
                ctx.startupFailures = 0;
                root.clearTransientState();

                if (res === PamResult.Error) {
                    ctx.state = Pam.Error;
                    ctx.errorTries++;
                    if (ctx.errorTries < 5) {
                        errorRetry.interval = 800;
                        errorRetry.restart();
                    }
                } else if (res === PamResult.MaxTries) {
                    ctx.state = Pam.MaxTries;
                } else if (res === PamResult.Failed) {
                    ctx.tries++;
                    if (ctx.tries < ctx.maxTries) {
                        ctx.state = Pam.Failed;
                        if (ctx.retryOnFail) Qt.callLater(ctx.start);
                    } else {
                        ctx.state = Pam.MaxTries;
                        abort();
                    }
                }

                root.flashMsg();
                stateReset.restart();
            }
        }

        Timer {
            id: errorRetry

            interval: 800
            onTriggered: ctx.start()
        }

        Timer {
            id: stateReset

            interval: 4000
            onTriggered: {
                if (ctx.state !== Pam.MaxTries)
                    ctx.state = Pam.None;
                ctx.errorTries = 0;
            }
        }

        Process {
            id: availProc

            onExited: code => { // qmllint disable signal-handler-parameters
                ctx.available = code === 0;
                ctx.availProcExited(code);
            }
        }
    }
}
