import Quickshell

// Shared state of the picker surfaces on all outputs.
LazyLoader {
    property string mode
    property Picker selection
    property bool spaceHeld
    property bool sound
    property bool ocr
    property bool freeze
    property bool capturing
    property bool closing
    property bool clipboardOnly

    signal startRecording()
    signal completeCapture(string path)
}
