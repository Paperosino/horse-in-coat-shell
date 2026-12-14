pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services
import qs.modules.nexus.common
PageBase {
 id:root
 title:Tr.tr("Users & sign-in");pageIcon:"manage_accounts"
 property var snapshot:({})
 property var selected:null
 property string draftName:""
 readonly property bool lastAdmin: !!selected?.administrator && (snapshot.users ?? []).filter(u => u.administrator).length === 1
 function inspect(person: var): void {
  draftName = person.realName ?? "";
  selected = person;
 }
 property string newName:""
 property string newRealName:""
 property bool newAdministrator:false
 property DesktopBackend backend:DesktopBackend {}
 function refresh():void {backend.call("accounts.status",{},value=>{if(!value.error){root.snapshot=value;if(root.selected)root.selected=(value.users??[]).find(u=>u.path===root.selected.path)??null;}});}
 function change(operation,args):void {backend.call(operation,args,value=>{if(!value.error)root.refresh();});}
 Component.onCompleted:refresh()
 SettingsColumn {
  width:root.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
  SettingsCard {
   title:Tr.tr("People on this computer");icon:"group"
   description:Tr.tr("Account changes use the system's AccountsService and polkit authorization.")
   badge: root.snapshot.users ? String(root.snapshot.users.length) : ""
   Repeater {
    model: (root.snapshot.users ?? []).slice().sort((a,b) => Number(b.current) - Number(a.current))
    RowButton {required property var modelData;text:modelData.realName||modelData.name;subtext:modelData.name+" · "+(modelData.administrator?Tr.tr("Administrator"):Tr.tr("Standard user"))+(modelData.current?" · "+Tr.tr("You"):"");trailingIcon:"chevron_right";icon:modelData.current?"manage_accounts":"person";onClicked:root.inspect(modelData)}
   }
   RowButton {text:Tr.tr("Refresh");icon:"refresh";disabled:root.backend.busy;onClicked:root.refresh()}
  }
  SettingsSheet {
      title: root.selected?.realName || root.selected?.name || Tr.tr("Accounts")
      requested: !!root.selected
      onDismissed: root.selected = null
      FeatureError { error: root.backend.error }
      SettingsCard {
       visible:!!root.selected;title:root.selected?.name ? "@" + root.selected.name : "";icon:"manage_accounts"
       badge: root.selected?.administrator ? Tr.tr("Administrator") : Tr.tr("Standard user")
       TextFieldRow {
        label: Tr.tr("Display name")
        objectName: "accountNameDraft"
        maximumLength: 128
        value: root.draftName
        onValueEdited: value => root.draftName = value
       }
       RowButton {
        visible: root.draftName.trim() !== (root.selected?.realName ?? "")
        text: Tr.tr("Save display name")
        icon: "save"
        disabled: root.backend.busy || !root.selected || !root.draftName.trim()
        onClicked: root.change("accounts.rename", {path:root.selected.path, realName:root.draftName.trim()})
       }
      }
      SettingsCard {
       title: Tr.tr("Sign-in and privileges")
       icon: "shield"
       ConfirmRow {
        objectName: "changeAccountRole"
        text: root.selected?.administrator ? Tr.tr("Make standard user") : Tr.tr("Make administrator")
        icon: "manage_accounts"
        confirmText: text
        subtext: root.lastAdmin ? Tr.tr("The last available administrator cannot be demoted.") : root.selected?.name ?? ""
        disabled: root.lastAdmin || !root.selected || root.backend.busy
        onConfirmed: root.change("accounts.role", {path: root.selected.path, administrator: !root.selected.administrator})
       }
       RowButton {text:root.selected?.current?Tr.tr("Change my password"):Tr.tr("Set this user's password");icon:"password";subtext:Tr.tr("Opens the system password tool. Administrator resets do not unlock an existing encrypted keyring.");disabled:root.backend.busy;onClicked:root.backend.call("accounts.password",{name:root.selected.name,current:root.selected.current})}
      }
  }
  SettingsForm {
   title:Tr.tr("Add a user");icon:"person_add";expanded:false
   description:Tr.tr("Create the account, then select it above and set its initial password. Until then it cannot sign in.")
   TextFieldRow {label:Tr.tr("User name");value:root.newName;maximumLength:32;placeholderText:"alex";onValueEdited:value=>root.newName=value}
   TextFieldRow {label:Tr.tr("Display name");value:root.newRealName;maximumLength:128;onValueEdited:value=>root.newRealName=value}
   ToggleRow {text:Tr.tr("Administrator");checked:root.newAdministrator;onToggled:root.newAdministrator=checked}
   RowButton {text:Tr.tr("Create user");icon:"person_add";disabled:root.backend.busy||!/^[a-z_][a-z0-9_-]{0,31}$/.test(root.newName);onClicked:root.change("accounts.create",{name:root.newName,realName:root.newRealName,administrator:root.newAdministrator})}
  }
  SettingsCard {
   badge: String(root.snapshot.sessions?.length ?? 0)
   title:Tr.tr("Active sessions");icon:"devices";collapsible:true;expanded:false
   description:Tr.tr("Ending another session closes its applications. Save its work first.")
   Repeater {model:root.snapshot.sessions??[]
    SettingsCard {id:session;required property var modelData;title:modelData.user+" · "+modelData.id;icon:"desktop_windows"
     RowButton {text:Tr.tr("Switch to this session");icon:"switch_account";disabled:session.modelData.current||root.backend.busy;onClicked:root.change("accounts.activate",{id:session.modelData.id})}
     ConfirmRow {confirmText:Tr.tr("Confirm ending this session");text:Tr.tr("End session");icon:"logout";disabled:session.modelData.current||root.backend.busy;onConfirmed:{root.change("accounts.terminate",{id:session.modelData.id,confirmed:true});}}
    }
   }
  }
  SettingsCard {
   collapsible: true
   expanded: !!root.snapshot.fingerprintReader
   title:Tr.tr("Fingerprint");icon:"fingerprint";description:root.snapshot.fingerprintReader||Tr.tr("A compatible reader and fprintd are required.")
   Repeater {model:root.snapshot.fingers??[]
    SettingsCard {id:enrolled;required property string modelData;title:Tr.tr(modelData);icon:"fingerprint"
     RowButton {text:Tr.tr("Verify fingerprint");icon:"verified_user";disabled:root.backend.busy;onClicked:root.backend.call("accounts.fingerprint-verify",{finger:enrolled.modelData})}
     ConfirmRow {confirmText:Tr.tr("Confirm removing fingerprint");text:Tr.tr("Remove fingerprint");icon:"delete";disabled:root.backend.busy;onConfirmed:{root.change("accounts.fingerprint-delete",{finger:enrolled.modelData,confirmed:true});}}
    }
   }
   InfoRow {visible:!(root.snapshot.fingers??[]).length;label:Tr.tr("Enrolled fingers");value:Tr.tr("None")}
   GenericSettingRow {id:finger;property string choice:"right-index-finger";spec:({label:"Finger",type:"choice",choices:["right-index-finger","right-thumb","left-index-finger","left-thumb","right-middle-finger","right-ring-finger","right-little-finger","left-middle-finger","left-ring-finger","left-little-finger"],value:choice});onEdited:value=>choice=value}
   RowButton {text:Tr.tr("Enrol fingerprint");subtext:Tr.tr("Follow the reader instructions in the system enrolment tool, then refresh. This does not change your PAM login policy.");icon:"fingerprint";disabled:!root.snapshot.fingerprintReader||root.backend.busy;onClicked:root.backend.call("accounts.fingerprint-enroll",{finger:finger.choice})}
  }
  FeatureError {error:root.backend.error}
 }
}
