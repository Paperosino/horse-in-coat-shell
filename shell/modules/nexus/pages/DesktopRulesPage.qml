pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
PageBase {
 id:root
 property bool devicesOnly:false
 property bool tabletsOnly:false
 title:tabletsOnly?Tr.tr("Graphics tablets & pens"):Tr.tr(devicesOnly?"Individual input devices":"Application rules")
 pageIcon:devicesOnly?"devices":"rule"
 property var form:({})
 property var selectedWindow:null
 readonly property int matchingWindows:{
  if(form.regex||form.matchModal!==undefined)return -1;
  if(!form.application)return 0;
  return (DesktopRules.data.windows??[]).filter(w=>w.application===form.application&&(!form.title||w.title===form.title)&&(!form.initialTitle||w.initialTitle===form.initialTitle)&&(form.matchXwayland===undefined||w.xwayland===form.matchXwayland)).length;
 }
 readonly property var openApplications:{
  const rows=[];
  for(const win of DesktopRules.data.windows??[]){if(win.application&&!rows.some(row=>row.value===win.application))rows.push({value:win.application,label:win.application});}
  return rows;
 }
 function editRule(rule):void {
  selectedWindow=null;
  form=JSON.parse(JSON.stringify(rule));
  matchScope=form.initialTitle?"initial":form.title?"title":"application";
 }
 function newRule():void {editRule({name:"",application:"",enabled:true,regex:false,mode:LayoutModes.mode||"all"});}
 function pickApplication(application):void {
  if(!Object.keys(form).length)return;
  root.selectedWindow=null;root.matchScope="application";
  const next=Object.assign({},form,{name:form.name||application,application,title:"",initialTitle:"",regex:false,enabled:form.enabled!==false,mode:form.mode||LayoutModes.mode||"all"});
  delete next.matchModal;
  const windows=(DesktopRules.data.windows??[]).filter(w=>w.application===application);
  if(windows.length&&windows.every(w=>w.xwayland===windows[0].xwayland))next.matchXwayland=!!windows[0].xwayland;
  else delete next.matchXwayland;
  form=next;
 }
 function setScope(scope):void {
  root.matchScope=scope;
  const next=Object.assign({},form,{title:scope==="title"?(selectedWindow?.title??""):"",initialTitle:scope==="initial"?(selectedWindow?.initialTitle??""):"",regex:false});
  delete next.matchModal;form=next;
 }
 function pickWindow(window):void {
  if(!window||!Object.keys(form).length)return;
  selectedWindow=window;
  const title=window.title??"";
  root.matchScope="application";
  const pip=/^picture[- ]in[- ]picture$/i.test(title)||title==="Картинка в картинке";
  root.matchScope=pip?"title":"application";
  const next=Object.assign({},form,{name:form.name||window.application,application:window.application,title:pip?title:"",initialTitle:"",regex:false,enabled:form.enabled!==false,mode:form.mode||LayoutModes.mode||"all"});
  delete next.matchModal;next.matchXwayland=!!window.xwayland;form=next;
 }
 property var controls: DesktopRules.data.controls ?? ({side:"right",order:["minimize","maximize","close"]})
 function control(key,value):void { controls=Object.assign({},controls,{[key]:value}); }
 function toggleControl(name,enabled):void {
  const order=controls.order.filter(v=>v!==name);if(enabled)order.push(name);control("order",order);
 }
 function exactPattern(value):string {
  let pattern="^";
  for(const ch of value){if("\\^$.*+?()[]{}|".includes(ch))pattern+="\\";pattern+=ch;}
  return pattern+"$";
 }
 function preset(kind):void {
  if(kind==="pip")form=Object.assign({},form,{application:form.regex?form.application:exactPattern(form.application??""),title:"(?i)^(Picture[- ]in[- ]Picture|Картинка в картинке)$",regex:true,floating:true,pin:true,keepAspectRatio:true,noInitialFocus:true,titlebar:"hide"});
  else form=Object.assign({},form,{mode:"stacking",titlebar:"hide"});
 }
 property string deviceName:""
 property int saveRequest: 0
 readonly property Connections savedDevice: Connections {
  target: DesktopRules
  function onDeviceSaved(request: int): void {
   if (root.saveRequest === request) root.deviceName = "";
  }
 }
 property DesktopBackend tools:DesktopBackend {}
 property string matchScope:"application"
 property string deviceKind:""
 property var deviceValues:({})
 function change(key,value):void {
  const next=Object.assign({},form,{[key]:value});
  if(key==="x"||key==="y"){const other=key==="x"?"y":"x";if(next[other]===undefined)next[other]=0;next.floating=true;}
  if(key==="width"||key==="height"){const other=key==="width"?"height":"width";if(next[other]===undefined)next[other]=other==="width"?800:600;next.floating=true;}
  form=next;
 }
 function optional(key,value):void {const next=Object.assign({},form);if(value===null)delete next[key];else next[key]=value;form=next;}
 function pickDevice(d):void {
  saveRequest = 0;
  deviceKind = d.kind;
  deviceValues = Object.assign({}, DesktopRules.data.deviceRules.find(r=>r.name===d.name)?.values ?? {});
  deviceName = d.name;
 }
 function readPair(text: string, size: bool): var {
  const pieces = text.split(",").map(part => part.trim());
  if (pieces.length !== 2 || pieces.some(part => !part)) return null;
  const pair = pieces.map(Number);
  return pair.every(n => Number.isFinite(n) && Math.abs(n) <= 100000 && (!size || n >= 0)) ? pair : null;
 }
 Component.onCompleted:DesktopRules.refresh()
 SettingsColumn {
  width:root.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
  FeatureError {error:DesktopRules.error}
  SettingsHero {
   objectName: "hardwareGuide"
   visible: root.devicesOnly && !root.compactHeader
   warm: root.tabletsOnly
   heading: root.tabletsOnly ? Tr.tr("Map to monitor") : Tr.tr("A different feel for each device")
   hint: root.tabletsOnly ? Tr.tr("Choose a pen tablet, then match its active area in millimetres to a screen region in pixels.") : Tr.tr("Device overrides follow the device name. Reset an individual value to inherit the global setting again.")
   illustration: WidgetSample {
    symbols: root.tabletsOnly ? ["edit", "arrow_forward", "monitor"] : ["keyboard", "mouse", "tune"]
    compact: true
   }
  }
  SettingsCard {
   visible:root.devicesOnly
   title:Tr.tr("Connected devices")
   badge: String(devices.count)
   objectName: "deviceDirectory"
   icon:root.pageIcon
   RowButton {text:Tr.tr("Refresh connected devices and windows");icon:"refresh";onClicked:DesktopRules.refresh()}
   InfoRow {
    visible: root.devicesOnly && !devices.count && !DesktopRules.error
    label: root.tabletsOnly ? Tr.tr("Graphics tablets & pens") : Tr.tr("Individual input devices")
    value: deviceFilter.text ? Tr.tr("No results") : Tr.tr("No matching devices. Connect a device and refresh the list.")
   }
   SearchBar {
    id: deviceFilter
    Layout.fillWidth: true
    objectName: "deviceFilter"
    visible: (DesktopRules.data.devices ?? []).filter(d => !root.tabletsOnly || d.kind === "tablets").length > 1 || !!text
    placeholderText: Tr.tr("Find a device")
   }
   Repeater {
    id: devices
    model: root.devicesOnly?(DesktopRules.data.devices??[]).filter(d=>(!root.tabletsOnly||d.kind==="tablets") && (d.name+" "+d.kind).toLowerCase().includes(deviceFilter.text.trim().toLowerCase())):[]
    RowButton {
     required property var modelData
     text: modelData.name
     subtext: ({keyboards: Tr.tr("Keyboard"), mice: Tr.tr("Mouse"), tablets: Tr.tr("Graphics tablets & pens"),
        touchpads: Tr.tr("Touchpad")})[modelData.kind] ?? modelData.kind
     trailingIcon: "chevron_right"
     icon: modelData.kind === "tablets" ? "edit" : modelData.kind === "mice" ? "mouse"
          : modelData.kind === "keyboards" ? "keyboard" : "devices"
     onClicked:root.pickDevice(modelData)
    }
   }
  }
  SettingsCard {
   visible:!root.devicesOnly;title:Tr.tr("Saved application rules");icon:"rule"
   description:Tr.tr("Later rules take precedence. Editing a rule preserves its position.")
   badge: String(DesktopRules.data.rules?.length ?? 0)
   RowButton {text:Tr.tr("Create a rule");icon:"add";onClicked:root.newRule()}
   Repeater {model:DesktopRules.data.rules;RowLayout {
    spacing: Tokens.spacing.small
    required property var modelData
    required property int index
    Layout.fillWidth:true
    RowButton {Layout.fillWidth:true;text:parent.modelData.name||parent.modelData.application;subtext:parent.modelData.application+" · "+Tr.tr(parent.modelData.mode??"all")+(parent.modelData.enabled===false?" · "+Tr.tr("Disabled"):"");icon:"rule";onClicked:root.editRule(parent.modelData)}
    IconButton {icon:"arrow_upward";enabled:!DesktopRules.busy&&parent.index>0;onClicked:DesktopRules.call("move-rule",{id:parent.modelData.id,direction:-1})}
    IconButton {icon:"arrow_downward";enabled:!DesktopRules.busy&&parent.index<DesktopRules.data.rules.length-1;onClicked:DesktopRules.call("move-rule",{id:parent.modelData.id,direction:1})}
   }}
  }
  SettingsForm {
   visible:!root.devicesOnly;title:Tr.tr("Window controls");icon:"window";expanded:false
   description:Tr.tr("One button layout for shell titlebars and GTK applications. Applications may hide unavailable actions or provide their own header.")
   GenericSettingRow {spec:({label:"Button side",type:"choice",choices:[{value:"left",label:"Left"},{value:"right",label:"Right"}],value:root.controls.side});onEdited:v=>root.control("side",v)}
   Repeater {model:[{id:"minimize",label:"Minimize"},{id:"maximize",label:"Maximize"},{id:"close",label:"Close"}];ToggleRow {required property var modelData;text:Tr.tr(modelData.label);checked:root.controls.order.includes(modelData.id);onToggled:root.toggleControl(modelData.id,checked)}}
   GenericSettingRow {spec:({label:"Button order (left to right)",type:"choice",choices:["minimize,maximize,close","minimize,close,maximize","maximize,minimize,close","maximize,close,minimize","close,minimize,maximize","close,maximize,minimize"].map(v=>({value:v,label:v.split(",").map(k=>Tr.tr(k==="close"?"Close":k==="maximize"?"Maximize":"Minimize")).join(" · ")})),value:[...root.controls.order,...["minimize","maximize","close"].filter(v=>!root.controls.order.includes(v))].join(",")});onEdited:v=>root.control("order",v.split(",").filter(k=>root.controls.order.includes(k)))}
   RowButton {text:Tr.tr("Apply window controls");icon:"check";disabled:DesktopRules.busy;onClicked:DesktopRules.call("save-controls",root.controls)}
  }
  SettingsSheet {
      title: Tr.tr("Rule details")
      requested: !root.devicesOnly && Object.keys(root.form).length > 0
      onDismissed: { root.form = ({}); root.selectedWindow = null; }
      FeatureError { error: DesktopRules.error }
      SettingsCard {
       visible:!root.devicesOnly&&Object.keys(root.form).length>0;title:"";icon:"rule"
       description:Tr.tr("Dynamic appearance updates existing windows. Placement is applied when a window opens in the selected mode; switching modes does not move existing windows.")
       SettingsCard {
        objectName:"ruleWindowMatcher"
        title:Tr.tr("Window matching");icon:"filter_alt"
        description:Tr.tr("Use an open window to fill this rule's matching fields. Its name, window mode and effects stay unchanged.")
        InfoRow {visible:root.matchingWindows>=0;label:Tr.tr("Matching open windows");value:String(root.matchingWindows)}
        RowButton {text:Tr.tr("Refresh open windows");icon:"refresh";disabled:DesktopRules.busy;onClicked:DesktopRules.refresh()}
       GenericSettingRow {
        visible:!root.devicesOnly
        spec:({label:"Choose an open application",type:"choice",choices:[{value:"",label:"Choose an open application"},...root.openApplications],value:root.form.application??""})
        onEdited:value=>{if(value)root.pickApplication(value);}
       }
       GenericSettingRow {
        visible:!root.devicesOnly
        spec:({label:"Choose an open window",type:"choice",choices:[{value:"",label:"Choose an open window"},...DesktopRules.data.windows.map(w=>({value:w.address,label:w.application+" — "+w.title}))],value:DesktopRules.data.windows.some(w=>w.address===root.selectedWindow?.address)?root.selectedWindow.address:""})
        onEdited:value=>root.pickWindow(DesktopRules.data.windows.find(w=>w.address===value))
       }
       GenericSettingRow {
        visible:!root.devicesOnly&&!!root.selectedWindow
        spec:({label:"Apply rule to",type:"choice",choices:[{value:"application",label:"All windows of this application"},{value:"title",label:"Windows with the selected title"},...(root.selectedWindow?.initialTitle?[{value:"initial",label:"Windows with the same initial title"}]:[])],value:root.matchScope})
        onEdited:value=>root.setScope(value)
       }
       InfoRow {visible:!root.devicesOnly&&!!root.selectedWindow;label:Tr.tr("Rule matching");value:(root.form.application??"")+(root.form.title?" · "+root.form.title:root.form.initialTitle?" · "+root.form.initialTitle:"")}
       ToggleRow {
        visible:!root.devicesOnly&&!!root.selectedWindow&&!!root.selectedWindow.title
        text:Tr.tr("Match the selected window title too")
        checked:!!root.selectedWindow&&root.form.title===root.selectedWindow.title
        onToggled:root.setScope(checked?"title":"application")
       }
       InfoRow {visible:!root.devicesOnly&&!!root.selectedWindow;label:Tr.tr("Selected window");value:root.selectedWindow?.title??""}
       InfoRow {visible:!root.devicesOnly;label:Tr.tr("Detected application protocol");value:root.form.matchXwayland===undefined?Tr.tr("Any protocol"):root.form.matchXwayland?"X11 / XWayland":"Wayland"}

       }
       GenericSettingRow {spec:({label:"Apply in window mode",type:"choice",choices:[{value:"all",label:"All window modes"},{value:"stacking",label:"Stacking"},{value:"scrolling",label:"Scrolling"},{value:"tiling",label:"Tiling"},{value:"canvas",label:"Canvas"}],value:root.form.mode??"all"});onEdited:v=>root.change("mode",v)}
       TextFieldRow {label:Tr.tr("Rule name");value:root.form.name??"";onValueEdited:v=>root.change("name",v)}
       ToggleRow {text:Tr.tr("Rule enabled");checked:root.form.enabled!==false;onToggled:root.change("enabled",checked)}
       SettingsForm {
        title:Tr.tr("Advanced matching");icon:"filter_alt";expanded:false
        TextFieldRow {label:Tr.tr("Application class");value:root.form.application??"";onValueEdited:v=>root.change("application",v)}
        TextFieldRow {label:Tr.tr("Window title (optional)");value:root.form.title??"";onValueEdited:v=>root.change("title",v)}
        ToggleRow {text:Tr.tr("Match using regular expressions");checked:root.form.regex??false;onToggled:root.change("regex",checked)}
        TextFieldRow {label:Tr.tr("Initial window title (optional)");value:root.form.initialTitle??"";onValueEdited:value=>root.change("initialTitle",value)}
        Repeater {model:[{key:"matchXwayland",label:"XWayland window"},{key:"matchModal",label:"Modal window"}];GenericSettingRow {required property var modelData;spec:({label:modelData.label,type:"choice",choices:[{value:"any",label:"Any"},{value:"yes",label:"Yes"},{value:"no",label:"No"}],value:root.form[modelData.key]===undefined?"any":root.form[modelData.key]?"yes":"no"});onEdited:v=>root.optional(modelData.key,v==="any"?null:v==="yes")}}
       }
       SettingsForm {
        title:Tr.tr("Ready-made behaviours");icon:"auto_fix_high";expanded:false
        RowButton {text:Tr.tr("Application draws its own titlebar");subtext:Tr.tr("Hide the extra shell titlebar in stacking mode");icon:"window";onClicked:root.preset("csd")}
        RowButton {text:Tr.tr("Picture in picture");subtext:Tr.tr("Floating, pinned, proportional video without a shell titlebar");icon:"picture_in_picture";onClicked:root.preset("pip")}
       }
       SettingsCard {
        title:Tr.tr("Titlebar and appearance");icon:"palette";
        GenericSettingRow {spec:({label:"Shell titlebar",type:"choice",choices:[{value:"auto",label:"Follow application defaults"},{value:"show",label:"Show"},{value:"hide",label:"Hide"}],value:root.form.titlebar??"auto"});onEdited:v=>root.optional("titlebar",v==="auto"?null:v)}
        Repeater {
         model:[{key:"decorate",label:"Compositor decorations"},{key:"noShadow",label:"Disable shadow"},{key:"noBlur",label:"Disable blur"},{key:"noAnim",label:"Disable animations"},{key:"focusOnActivate",label:"Focus on application activation"}]
         GenericSettingRow {required property var modelData;spec:({label:modelData.label,type:"choice",choices:[{value:"default",label:"Default"},{value:"yes",label:"Enabled"},{value:"no",label:"Disabled"}],value:root.form[modelData.key]===undefined?"default":root.form[modelData.key]?"yes":"no"});onEdited:v=>root.optional(modelData.key,v==="default"?null:v==="yes")}
        }
        Repeater {model:[{key:"borderSize",label:"Border width",max:10},{key:"rounding",label:"Corner radius",max:60}];GenericSettingRow {required property var modelData;spec:({label:modelData.label,type:"int",min:0,max:modelData.max,value:root.form[modelData.key]??0,overridden:root.form[modelData.key]!==undefined});resettable:true;onEdited:v=>root.change(modelData.key,v);onResetRequested:root.optional(modelData.key,null)}}
       }
       SettingsCard {
       title:Tr.tr("Placement and focus");icon:"desktop_windows";
       GenericSettingRow {spec:({label:"Window placement",type:"choice",choices:[{value:"default",label:"Follow the desktop mode"},{value:"float",label:"Floating"},{value:"tile",label:"Tiled"}],value:root.form.floating===undefined?"default":root.form.floating?"float":"tile"});onEdited:v=>root.optional("floating",v==="default"?null:v==="float")}
       GenericSettingRow {spec:({label:"Monitor",type:"choice",choices:["",...Monitors.monitors.map(m=>m.name)],value:root.form.monitor??""});onEdited:v=>root.change("monitor",v)}
       StepperRow {label:Tr.tr("Workspace (0 follows defaults)");from:0;to:1000000;value:root.form.workspace??0;onMoved:v=>root.optional("workspace",v?v:null)}
       ToggleRow {text:Tr.tr("Start fullscreen");checked:root.form.fullscreen??false;onToggled:root.change("fullscreen",checked)}
       ToggleRow {text:Tr.tr("Center floating windows");checked:root.form.center??false;onToggled:root.change("center",checked)}
       ToggleRow {text:Tr.tr("Show on every workspace");checked:root.form.pin??false;onToggled:root.change("pin",checked)}
       GenericSettingRow {spec:({label:"Prevent idle sleep",type:"choice",choices:["none","focus","fullscreen","always"],value:root.form.idleInhibit??"none"});onEdited:v=>root.change("idleInhibit",v)}
       ToggleRow {text:Tr.tr("Keep aspect ratio");checked:root.form.keepAspectRatio??false;onToggled:root.change("keepAspectRatio",checked)}
       ToggleRow {text:Tr.tr("Do not take focus when opening");checked:root.form.noInitialFocus??false;onToggled:root.change("noInitialFocus",checked)}
       }
       SliderRow {label:Tr.tr("Window opacity");value:root.form.opacity??1;valueLabel:Math.round((root.form.opacity??1)*100)+"%";onMoved:v=>root.change("opacity",Math.max(.1,v))}
       SettingsForm {
        title:Tr.tr("Initial floating geometry");icon:"aspect_ratio";expanded:false
        GridLayout {
         Layout.fillWidth:true;columns:width>450*Tokens.scale?2:1
         Repeater {model:[{key:"x",label:"X position",min:-100000,max:100000,value:0},{key:"y",label:"Y position",min:-100000,max:100000,value:0},{key:"width",label:"Window width",min:100,max:16384,value:800},{key:"height",label:"Window height",min:80,max:16384,value:600}];StepperRow {required property var modelData;label:Tr.tr(modelData.label);from:modelData.min;to:modelData.max;value:root.form[modelData.key]??modelData.value;onMoved:v=>root.change(modelData.key,v)}}
        }
       }
       }
      footer: ActionGrid {
       anchors.fill: parent
       RowButton {text:Tr.tr("Save application rule");icon:"save";disabled:DesktopRules.busy||!root.form.application;onClicked:DesktopRules.call("save-rule",root.form)}
       RowButton {visible:!!root.form.id;text:Tr.tr("Delete application rule");icon:"delete";disabled:DesktopRules.busy;onClicked:{DesktopRules.call("delete-rule",{id:root.form.id});root.form={};}}
      }
  }
  SettingsSheet {
      objectName: "inputOverrides"
      title: root.deviceName
      requested: root.devicesOnly && !!root.deviceName
      onDismissed: root.deviceName = ""
      FeatureError { error: DesktopRules.error }
      SettingsCard {
       visible: root.devicesOnly && !!root.deviceName
       title: root.deviceKind === "keyboards" ? Tr.tr("Keyboard") : root.deviceKind === "tablets" ? Tr.tr("Map to monitor") : Tr.tr("Pointer")
       icon: root.deviceKind === "keyboards" ? "keyboard" : root.deviceKind === "tablets" ? "edit" : "mouse"
       badge: String(Object.keys(root.deviceValues).length)
       Repeater {
        model:(root.deviceKind==="keyboards"?[{key:"kb_layout",label:"Keyboard layouts (comma separated)",type:"string"},{key:"kb_variant",label:"Keyboard variants",type:"string"},{key:"kb_options",label:"Keyboard options",type:"string"},{key:"repeat_rate",label:"Repeat rate",type:"int",min:1,max:100},{key:"repeat_delay",label:"Repeat delay",type:"int",min:100,max:2000}]:root.deviceKind==="tablets"?[{key:"output",label:"Map to monitor",type:"choice",choices:[{value:"",label:"All monitors"},{value:"current",label:"Current monitor"},...Monitors.monitors.map(m=>({value:m.name,label:m.description||m.name}))]},{key:"transform",label:"Rotation / flip (0–7)",type:"int",min:0,max:7},{key:"relative_input",label:"Relative input",type:"bool"},{key:"left_handed",label:"Left handed",type:"bool"},{key:"absolute_region_position",label:"Absolute mapped region position",type:"bool"}]:[{key:"sensitivity",label:"Pointer sensitivity",type:"slider",min:-1,max:1},{key:"accel_profile",label:"Pointer acceleration",type:"choice",choices:["","flat","adaptive"]},{key:"left_handed",label:"Left handed",type:"bool"},{key:"natural_scroll",label:"Natural scrolling",type:"bool"},{key:"scroll_factor",label:"Scroll speed",type:"slider",min:.1,max:10},...(/touchpad|trackpad|synaptics|elan/i.test(root.deviceName)?[{key:"tap-to-click",label:"Tap to click",type:"bool"},{key:"disable_while_typing",label:"Disable while typing",type:"bool"}]:[])])
        GenericSettingRow {
         required property var modelData
         spec:Object.assign({},modelData,{value:root.deviceValues[modelData.key]??(modelData.type==="bool"?false:modelData.type==="string"||modelData.type==="choice"?"":modelData.key==="repeat_rate"?25:modelData.key==="repeat_delay"?600:modelData.key==="sensitivity"||modelData.key==="transform"?0:1),step:.01,overridden:root.deviceValues[modelData.key]!==undefined})
         resettable:true
         onEdited:v=>root.deviceValues=Object.assign({},root.deviceValues,{[modelData.key]:v})
         onResetRequested:{const next=Object.assign({},root.deviceValues);delete next[modelData.key];root.deviceValues=next;}
        }
       }
      }
      Repeater {
       id: areas
       function editor(i: int): var { return itemAt(i); }
       model: root.deviceKind === "tablets" && !!root.deviceName ? [
        {size:"active_area_size", offset:"active_area_position", title:Tr.tr("Tablet surface · mm"), icon:"edit"},
        {size:"region_size", offset:"region_position", title:Tr.tr("Screen region · px"), icon:"monitor"}
       ] : []
       SettingsCard {
        id: area
        readonly property alias pairs: dimensions
        required property var modelData
        title: modelData.title
        icon: modelData.icon
        description: Tr.tr("Two numbers separated by a comma; 0, 0 uses the default area.")
        Repeater {
         id: dimensions
         model: [area.modelData.size, area.modelData.offset]
         TextFieldRow {
          id: pair
          required property string modelData
          required property int index
          objectName: "pair-" + modelData
          label: index === 0 ? Tr.tr("Width, height") : Tr.tr("Offset X, Y")
          value: (root.deviceValues[modelData] ?? [0,0]).join(", ")
          readonly property var parsed: root.readPair(field.text, index === 0)
          subtext: parsed ? "" : Tr.tr("Enter two valid numbers separated by a comma.")
         }
        }
       }
      }
      RowButton {
       id: saveDevice
       objectName: "saveOverrides"
       text: Tr.tr("Save device overrides")
       icon: "save"
       disabled: DesktopRules.busy || !valid
       readonly property bool valid: {
        for (let i = 0; i < areas.count; ++i) {
         const area = areas.editor(i);
         const fields = area?.pairs;
         if (!fields || fields.count !== 2) return false;
         for (let j = 0; j < fields.count; ++j) if (!fields.itemAt(j)?.parsed) return false;
        }
        return true;
       }
       onClicked: {
        const next = Object.assign({}, root.deviceValues);
        for (let i = 0; i < areas.count; ++i) {
         const area = areas.editor(i);
         const fields = area.pairs;
         for (let j = 0; j < fields.count; ++j) {
          const pair = fields.itemAt(j);
          if (next[pair.modelData] || pair.parsed.some(v => v !== 0)) next[pair.modelData] = pair.parsed;
         }
        }
        root.saveRequest = DesktopRules.saveDevice(root.deviceName, next);
       }
      }
      ConfirmRow {
       text: Tr.tr("Use global settings for this device")
       confirmText: text
       icon: "restart_alt"
       disabled: DesktopRules.busy
       onConfirmed: root.saveRequest = DesktopRules.saveDevice(root.deviceName, {})
      }
  }
  SettingsForm {
   visible:root.tabletsOnly;title:Tr.tr("Pen and tablet buttons");icon:"touch_app";expanded:false
   description:Tr.tr("Drawing applications can handle tablet buttons themselves. For device-wide remapping, use the installed input-remapper tool; ordinary keyboard shortcuts remain separate.")
   RowButton {text:Tr.tr("Open device button mapping");icon:"tune";disabled:root.tools.busy;onClicked:root.tools.call("professional.remapper",{})}
   RowButton {text:Tr.tr("Open keyboard shortcuts");icon:"keyboard";onClicked:root.nState?.openPage("shortcuts")}
   FeatureError {error:root.tools.error}
  }

 }
}
