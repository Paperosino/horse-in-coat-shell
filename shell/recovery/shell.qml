//@ pragma AppId org.hics.Shell
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io

// Deliberately independent of Config, extensions and the normal services graph.
ShellRoot {
 id: root
 property var data: ({})
 IpcHandler {
  target: "sessionControl"
  function transition(mode: string): bool {
   if (!["on", "resume"].includes(mode)) return false;
   Qt.exit(mode === "on" ? 75 : 76);
   return true;
  }
 }
 property list<string> helperCommand: ["python3", Quickshell.shellDir + "/../assets/shell_recovery.py"]
 property string error: ""
 property bool receivedReply: false
 property bool confirmation: false
 property real now: Date.now()
 readonly property int remaining: Math.max(0,Math.ceil(((data.pending?.deadline??0)*1000-now)/1000))
 Timer { interval:1000;repeat:true;running:!!root.data.pending?.token;onTriggered:{root.now=Date.now();if(root.remaining===0&&!worker.running)root.invoke("status");} }
 readonly property bool ru: Qt.locale().name.startsWith("ru")
 function tr(en, ruText) { return ru ? ruText : en; }
 function invoke(action) {
  if (worker.running) return;
  confirmation = false;
  error = ""; receivedReply = false; worker.command = [...root.helperCommand, action]; worker.running = true;
 }
 Component.onCompleted: invoke("status")
 Process {
  id: worker
  stdout: StdioCollector { onStreamFinished: {
   if (!text.trim()) return;
   try {
    const value=JSON.parse(text);
    if (!value || typeof value!=="object" || Array.isArray(value)) throw new Error("Expected recovery object");
    root.receivedReply=true;
    if(value.error)root.error=String(value.error);else {root.now=Date.now();root.data=value;}
   } catch(e) {root.error=root.tr("Recovery service returned an invalid response.","Служба восстановления вернула некорректный ответ.");}
  } }
  stderr: StdioCollector { onStreamFinished: {if(text.trim())root.error=text.trim().slice(0,2048);} }
  onExited: (code,status) => {if(!root.error&&(code||status||!root.receivedReply))root.error=root.tr("Recovery operation failed. Check that the HICS package is installed completely.","Операция восстановления не выполнена. Проверьте полноту установки пакета HICS.");}

 }
 // Safe mode must also work when the theme, fonts or normal QML modules fail.
 component RecoveryAction: Button {
  id: action
  property bool primary: false
  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: Math.max(48, caption.implicitHeight + 20)
  enabled: !worker.running
  background: Rectangle {
   radius: action.down ? 14 : Math.min(26, height/2)
   color: !action.enabled ? "#36333e" : action.primary ? (action.down ? "#af9bda" : "#d0bcff")
     : action.down ? "#51475f" : "#393240"
   border.width: action.visualFocus ? 2 : 0
   border.color: action.primary ? "#ffffff" : "#d0bcff"
  }
  contentItem: Text {
   id: caption
   text: action.text
   color: action.enabled && action.primary ? "#251d35" : "#e6e1e5"
   font.pixelSize: 16
   font.weight: Font.Medium
   horizontalAlignment: Text.AlignHCenter
   verticalAlignment: Text.AlignVCenter
   wrapMode: Text.Wrap
   renderType: Text.QtRendering
  }
 }
 component Copy: Text {
  Layout.fillWidth: true
  Layout.minimumWidth: 0
  textFormat: Text.PlainText
  wrapMode: Text.Wrap
  color: "#cac4d0"
  font.pixelSize: 16
  renderType: Text.QtRendering
 }
 FloatingWindow {
  id: window
  visible: true
  title: "hics — " + root.tr("Safe mode", "Безопасный режим")
  implicitWidth: Math.min(760, (screen?.width ?? 840) - 32)
  implicitHeight: Math.min(680, (screen?.height ?? 740) - 48)
  color: "#1c1b22"
  onVisibleChanged: if (!visible) Qt.callLater(() => window.visible = true)
  Shortcut {
   sequence: "Escape"
   enabled: root.confirmation
   onActivated: {root.confirmation = false; restoreButton.forceActiveFocus();}
  }
  ScrollView {
   id: view
   anchors.fill: parent
   anchors.margins: window.width < 500 ? 14 : 26
   contentWidth: availableWidth
   ColumnLayout {
    id: recoveryContent
    width: view.availableWidth - 8
    spacing: 16
    Rectangle {
     Layout.fillWidth: true
     implicitHeight: hero.implicitHeight + 40
     radius: 28
     color: "#393047"
     ColumnLayout {
      id: hero
      anchors.fill: parent
      anchors.margins: 20
      spacing: 10
      Copy {
       text: "hics  ·  " + root.tr("Safe mode", "Безопасный режим")
       color: "#d0bcff"
       font.weight: Font.DemiBold
      }
      Copy {
       text: root.tr("Restore your desktop", "Восстановление рабочего стола")
       font.pixelSize: window.width < 330 ? 19 : window.width < 500 ? 24 : 30
       font.weight: Font.DemiBold
       color: "#f1e9fa"
      }
      Copy {
       text: root.tr("Extensions are off. You can restart the shell without closing your applications.",
                     "Расширения отключены. Можно перезапустить оболочку, не закрывая приложения.")
      }
     }
    }
    Copy {
     id: recoveryWarningText
     objectName: "recoveryWarning"
     visible: !!root.data.recoveryWarning
     text: root.tr("Some settings could not be restored.", "Часть настроек не удалось восстановить.") + "\n" + (root.data.recoveryWarning || "")
     color: "#ffb4ab"
    }
    Rectangle {
     Layout.fillWidth: true
     implicitHeight: content.implicitHeight + 36
     radius: 24
     color: "#28252f"
     ColumnLayout {
      id: content
      anchors.fill: parent
      anchors.margins: 18
      spacing: 14
      Copy {
       text: root.data.pending?.token ? root.tr("Trial configuration", "Пробное восстановление")
           : root.tr("Startup checkpoint", "Точка восстановления")
       font.pixelSize: 20
       font.weight: Font.Medium
       color: "#e6e1e5"
      }
      Copy {
       visible: !root.data.pending?.token
       text: root.data.startupCheckpoint?.available
         ? root.tr("Restore shell appearance and panels. Display layouts, passwords and system settings stay unchanged.",
                   "Можно восстановить оформление и панели. Расположение мониторов, пароли и системные настройки сохранятся.")
         : root.tr("No checkpoint is available. Try normal startup or refresh the status.",
                   "Точки восстановления пока нет. Попробуйте обычный запуск или обновите состояние.")
      }
      Copy {
       visible: root.confirmation
       color: "#d0bcff"
       text: root.tr("Apply the checkpoint for a trial? Confirm it in the normal shell to keep it.",
                     "Применить точку восстановления на пробу? Чтобы сохранить изменения, подтвердите их в обычной оболочке.")
      }
      RecoveryAction {
       id: restoreButton
       objectName: "restoreStartup"
       visible: !!root.data.startupCheckpoint?.available && !root.data.pending?.token
       primary: root.confirmation
       text: root.confirmation ? root.tr("Apply for a trial", "Применить на пробу") : root.tr("Review recovery", "Проверить параметры восстановления")
       onClicked: {
        if (root.confirmation) root.invoke("restore");
        else { root.confirmation = true; cancelButton.forceActiveFocus(); }
       }
      }
      RecoveryAction {
       id: cancelButton
       visible: root.confirmation
       text: root.tr("Cancel", "Отмена")
       onClicked: { root.confirmation = false; restoreButton.forceActiveFocus(); }
      }
      Copy {
       visible: !!root.data.pending?.token
       text: root.tr("Time left: %1 s. Start the normal shell and confirm the changes or the previous settings will return.",
                     "Осталось %1 с. Запустите обычную оболочку и подтвердите изменения, иначе вернутся прежние настройки.").arg(root.remaining)
       color: "#d0bcff"
      }
      Rectangle {
       visible: !!root.data.pending?.token
       Layout.fillWidth: true
       implicitHeight: 8
       radius: 4
       color: "#494451"
       Rectangle { width: parent.width * Math.min(1,root.remaining / 30); height: parent.height; radius: 4; color: "#d0bcff" }
      }
     }
    }
    Copy {visible: worker.running; text: root.tr("Working…", "Выполняется…"); color: "#d0bcff"}
    Copy {visible: !!root.error; text: root.error; color: "#ffb4ab"}
    GridLayout {
     Layout.fillWidth: true
     columns: width < 520 ? 1 : 2
     columnSpacing: 12
     rowSpacing: 12
     RecoveryAction {
      objectName: "resumeStartup"
      primary: !root.confirmation
      enabled: !worker.running && !root.confirmation
      text: root.tr("Try normal startup", "Обычный запуск")
      onClicked: root.invoke("resume")
     }
     RecoveryAction {
      text: root.tr("Refresh status", "Обновить состояние")
      onClicked: root.invoke("status")
     }
    }
   }
  }
 }
}
