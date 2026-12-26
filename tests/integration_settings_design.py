#!/usr/bin/env python3
"""Render the real settings UI and verify disclosure, narrow forms and navigation."""
import json
import select
import ast
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
from integration_support import require_wayland_session, resize_nested_compositor, snapshot_qml_runtime, run_snapshot_qml
require_wayland_session()
ROOT=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='hics-settings-design-') as directory:
    base=Path(directory);shutil.copytree(ROOT/'shell',base/'shell',ignore=shutil.ignore_patterns('plugin','extras','__pycache__'))
    (base/'config/hics').mkdir(parents=True)
    (base/'config/hics/shell.json').write_text('{"appearance":{"reducedMotion":true}}')
    (base/'shell/shell.qml').write_text('''import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common
import qs.services
ShellRoot {
 id:root
 property int hierarchyPhase:0
 property int demoStep:0
 property bool pendingCapture:false
 property bool panelEdited:false
 property int panelAttempts:0
 property bool checkedHistory:false
 property bool checkedConversation:false
 property QtObject historyFixture: QtObject {
  property var settings:({enabled:true})
  property bool capturing:true
  property bool busy:false
  property string error:""
  property var entries:Array.from({length:256},(_,i)=>({id:String(i),text:"Notes "+i,pinned:i%3===0,isBinary:false,application:i===255?"Editor":"Mail",timestamp:1730000000+i}))
 }
 property int searchStep:0
 property var demoPreference
 property bool hierarchyDone:false
 property int layoutAttempts:0
 property int previewAttempts:0
 property int phase:0
 property bool narrow:false
 property bool controlledExpanded:false
 readonly property var detailRoutes: ({
  "ethernet-detail": ["network", 1], "vpn-provider": ["network", 4], "vpn-editor": ["network", 7], "bt-detail": ["bluetooth", 1], "bt-pair": ["bluetooth", 2],
  "layout-picker":["keyboard",1],"all-networks":["network",5],"saved-networks":["network",6],
  "vpn-plugins":["network",8],"add-network":["network",2],"wifi-detail":["network",3],
  "wallpapers":["appearance",1],"wallpaper-folder":["appearance",2],"colours":["appearance",3]
 })
 property var shots:["dock","network","audio","display","shortcuts","session-recovery","touchpad","apps","app-info","keyboard","panels","statusbar-layout","panel-options","panel-status-icons","panel-clock","panel-launcher","panel-tray","panel-active-window","panel-workspaces","dashboard-test","sidebar-test","utilities-test","volumes-test","mouse","cursor","gestures","region","storage","performance","application-rules","passwords","operations","backup","file-search","presentation","focus","file-integration","accessibility","clipboard","bluetooth","power","accounts","firmware","tablets","colour-profiles","configuration-history","about","layout-picker","all-networks","saved-networks","add-network","wifi-detail","vpn-plugins","wallpapers","wallpaper-folder","colours","themes","icons","cursor-theme","live-wallpapers","canvas","media","notifications","datetime","daily","printers","sharing","input-devices","appearance","desktop-profiles","windows","projects","default-apps","autostart","plugins","assistant","desktop-health","self-healing","first-steps","services","settings-workbench","session-services","shell-style","ethernet-detail", "vpn-provider", "vpn-editor", "bt-detail", "bt-pair"]
 FloatingWindow {
  id:win;visible:true;implicitWidth:1180;implicitHeight:820;color:Colours.palette.m3surface
  contentItem.Config.screen:screen?.name??""
  contentItem.Tokens.screen:screen?.name??""
  Item {
   visible:false
   InfoRow {id:longInfo;width:720;label:"Description";value:"A detailed explanation that should sit below its label instead of wrapping in the right half of the settings row."}
   InfoRow {id:shortInfo;width:720;label:"Status";value:"Ready"}
   InfoRow {id:narrowInfo;width:320;label:"Status";value:"Ready"}
   FeatureError {id:busError;error:"Not connected to D-Bus server"}
  }
  Nexus {id:settings;width:root.narrow?560:parent.width;height:parent.height;visible:!fixture.visible}
  PageBase {
   id:fixture;x:20;y:20;width:root.narrow?360:parent.width-40;height:parent.height-40;visible:false;title:"Design regression";nState:settings.nState
   ColumnLayout {
    width:fixture.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
    Item {id:lateRows;Layout.preferredHeight:0}
    Repeater {model:20;InfoRow {label:"Position";value:"Retained while a section opens"}}
    SettingsCard {
     id:advanced;title:"Advanced";icon:"settings";collapsible:true;expanded:root.controlledExpanded;expansionHandler:value=>root.controlledExpanded=value
     TextFieldRow {id:field;objectName:"designAdvancedField";label:"Long setting label which must remain readable on a narrow screen";value:"Preserved"}
    }
   }
  }
 }
 function named(item,name){if(item.objectName===name)return item;for(const child of item.children??[]){const found=named(child,name);if(found)return found;}return null;}
 function check(value,message){if(!value){console.error("DESIGN_FAIL",message);Qt.exit(1);return false;}return true;}
 Component.onCompleted:{settings.nState.screen=Quickshell.screens[0];settings.nState.isWindow=true;}
 Timer {
  interval:400;repeat:true;running:true
  onTriggered:{
   if(root.pendingCapture)return;
   if(!root.hierarchyDone){
    if(root.searchStep<10){
     const field=root.named(settings,"settingsSearchField");
     if(root.searchStep===0){
      for(const page of PageRegistry.navigationPages){
       const ids=PageRegistry.relatedPages[page.id]??[];
       if(!root.check(ids.length===2 && ids[0]!==ids[1] && !ids.includes(page.id) && PageRegistry.entries(ids).length===2,"invalid related settings for "+page.id))return;
      }
      field.forceActiveFocus();field.text="тшпре дшпре";
     }else if(root.searchStep===1){
      const list=root.named(settings,"settingsSearchResults");
      if(!root.check(list.visible && list.count && list.currentItem?.modelData.target==="nightLight","keyboard-layout correction did not reach the live search list"))return;
      root.pendingCapture=true;
      settings.grabToImage(result=>{
       result.saveToFile("/tmp/hics-settings-search.png");
       list.currentItem.clicked(null);
       root.pendingCapture=false;
      });
     }else if(root.searchStep===2){
      if(!root.check(!settings.nState.searchOpen && !!root.named(settings,"nightLight"),"search failed to open display settings"))return;
      const sections=root.named(settings,"settingsContents");
      if(!root.check(sections?.visible,"missing page contents"))return;
      sections.clicked();
     }else if(root.searchStep===3){
      const entry=root.named(settings.Controls.Overlay.overlay,"jump-displayProfiles");
      if(!root.check(entry?.visible,"display profiles missing from page contents"))return;
      entry.clicked(null);
     }else if(root.searchStep===4){
      const profiles=root.named(settings,"displayProfiles");
      if(!root.check(profiles?.dialog.opened,"profiles dialog did not open"))return;
      profiles.dialog.close();
     }else if(root.searchStep===5){
      if(!root.check(!root.named(settings,"displayProfiles").expanded,"profiles remained expanded"))return;
      root.named(settings,"settingsContents").clicked();
     }else if(root.searchStep===6){
      const related=root.named(settings.Controls.Overlay.overlay,"related-colour-profiles");
      if(!root.check(related?.visible,"missing monitor colour link"))return;
      related.clicked(null);
     }else if(root.searchStep===7){
      if(!root.check(PageRegistry.pages[settings.nState.currentPageIdx].id==="colour-profiles","incorrect related page"))return;
      settings.nState.goBack();
     }else if(root.searchStep===8){
      if(!root.check(!!root.named(settings,"nightLight"),"return from related page lost display"))return;
      settings.nState.goBack();
     }else if(!root.check(settings.nState.showingSection,"back after search did not restore home"))return;
     ++root.searchStep;
     return;
    }
    if(root.hierarchyPhase===2 && root.demoStep<4){
     const playerButton=root.named(settings,"settingsDemoButton");
     if(!root.check(!!playerButton && playerButton.topic==="storage","missing storage demo"))return;
     const demo=root.named(settings.Controls.Overlay.overlay,"onboarding-demo");
     if(root.demoStep===0){
      if(!root.check(!playerButton.loaded && !demo,"demo loaded before click"))return;
      root.demoPreference=Onboarding.data.settings.showDemos;
      playerButton.clicked();
     }else if(root.demoStep===1){
      if(!root.check(demo && !demo.animate && playerButton.loaded,"demo must respect reduced motion"))return;
      demo.togglePlayback();
     }else if(root.demoStep===2){
      if(!root.check(demo.animate && Onboarding.data.settings.showDemos===root.demoPreference,"demo changed tour preferences"))return;
      root.pendingCapture=true;
      demo.grabToImage(result=>{
       result.saveToFile("/tmp/hics-settings-storage-demo.png");
       playerButton.requested=false;
       Qt.callLater(()=>{root.pendingCapture=false;});
      });
     }else if(!root.check(!playerButton.loaded && !demo,"demo not released on close"))return;
     ++root.demoStep;
     return;
    }
    const step=root.hierarchyPhase++;
    if(step===0){
     if(!root.check(PageRegistry.sections.length===10 && settings.nState.showingSection,"settings must open at Home with ten sidebar categories"))return;
     if(!root.check(longInfo.stacked && narrowInfo.stacked && !shortInfo.stacked,"adaptive information row layout failed"))return;
     if(!root.check(!!busError.explanation && !busError.expanded,"technical error should start collapsed"))return;
     busError.expanded=true;
     busError.error="Another error";
     if(!root.check(!busError.expanded && !busError.explanation,"stale service error details"))return;
     const ids=PageRegistry.navigationPages.map(page=>page.id);
     if(!root.check(ids.every(id=>root.shots.includes(id)),"missing screenshots for "+ids.filter(id=>!root.shots.includes(id)).join(", ")))return;
     if(!root.check(ids.every((id,index)=>ids.indexOf(id)===index) && PageRegistry.navigationPages.every(page=>page.pageIndex>=0),"categories contain duplicated or invalid pages"))return;
     settings.grabToImage(result=>{result.saveToFile("/tmp/hics-settings-home.png");settings.nState.openSection("system");});
    }
    if(step===1){
     if(!root.check(!!root.named(settings,"settingsSectionOverview"),"system overview did not load"))return;
     if(!root.check(!!root.named(settings,"sectionHero-system"),"system overview missing display shortcut"))return;
     const link=root.named(settings,"settings-link-storage");
     if(!root.check(!!link,"storage is missing from System"))return;
     settings.grabToImage(result=>{result.saveToFile("/tmp/hics-settings-system-overview.png");link.clicked();});
    }
    if(step===2){if(!root.check(!settings.nState.showingSection && settings.nState.sectionId==="system" && PageRegistry.pages[settings.nState.currentPageIdx].id==="storage","category link did not open its settings"))return;settings.nState.goBack();}
    if(step===3){if(!root.check(settings.nState.showingSection && settings.nState.sectionId==="system","Back did not restore the category"))return;root.narrow=true;settings.nState.openSection("personalisation");}
    if(step===4){if(!root.check(settings.compactNavigation && !!root.named(settings,"sectionHero-personalisation"),"narrow settings did not collapse navigation"))return;settings.grabToImage(result=>{result.saveToFile("/tmp/hics-settings-category-narrow.png");settings.nState.openPage("themes");});}
    if(step===5){if(!root.check(!settings.nState.showingSection&&settings.nState.subPageIdxStack[0]===4,"saved theme route did not open its detail page"))return;settings.nState.goBack();}
    if(step===6){if(!root.check(settings.nState.subPageIdxStack.length===0,"Back did not close the detail page"))return;settings.nState.goBack();}
    if(step===7){if(!root.check(settings.nState.showingSection&&settings.nState.sectionId==="personalisation","Back lost the source category"))return;settings.nState.openPage("appearance");}
    if(step===8){if(!root.check(!settings.nState.showingSection&&PageRegistry.pages[settings.nState.currentPageIdx].id==="appearance","same-index page opening remained stuck on the category"))return;root.narrow=false;settings.nState.openPage("audio");}
    if(step===9)settings.nState.openPage("themes");
    if(step===10 && !root.check(settings.nState.subPageIdxStack[0]===4,"a stale stack consumed another page detail route"))return;
    if(step===11)settings.nState.openSection("home");
    const categories=["devices","connections","applications","language","accessibility","privacy","maintenance"];
    if(step>=12 && step<12+categories.length*2){
     const index=Math.floor((step-12)/2),id=categories[index];
     if((step-12)%2===0)settings.nState.openSection(id);
     else if(!root.check(settings.nState.sectionId===id && (PageRegistry.section(id).landing || !!root.named(settings,"settingsSectionOverview")),"category failed to load: "+id))return;
     else if(!PageRegistry.section(id).landing){
      if(!root.check(!!root.named(settings,"sectionHero-"+id),"missing category action "+id))return;
      root.pendingCapture=true;
      settings.grabToImage(result=>{
       result.saveToFile("/tmp/hics-settings-"+id+"-overview.png");
       root.pendingCapture=false;
      });
     }
    }
    if(step===12+categories.length*2){root.hierarchyDone=true;settings.nState.openSection("home");console.log("SETTINGS_HIERARCHY_OK");}
    return;
   }
   if(root.phase<root.shots.length*2){
    const index=Math.floor(root.phase/2);
    if(root.phase%2===0){
     if(index>0&&root.shots[index-1]==="keyboard"&&Quickshell.env("HICS_TEST_WIDGET")){
      const characters=root.named(settings,"desktopCharacterPicker"),methods=root.named(settings,"desktopInputMethods");
      if(!root.check(characters?.items.length>0&&methods?.snapshot.running&&methods.snapshot.methods.length===2,"character picker or input method group controls did not load"))return;
     }
     root.narrow=["keyboard","statusbar-layout","panel-tray","cursor"].includes(root.shots[index]);
     const route=root.detailRoutes[root.shots[index]];
     if(route){
      settings.nState.openPage(route[0]);
      if(root.shots[index]==="wifi-detail"){
       settings.nState.selectedNetworkSsid="hics fixture";
       settings.nState.networkDetailsFromSaved=true;
      }
      if(root.shots[index]==="wallpaper-folder")settings.nState.selectedWallpaperCategory="fixture";
      settings.nState.openSubPage(route[1]);
     }else if(root.shots[index]==="app-info") {
      settings.nState.openPage("apps");
      settings.nState.selectedApp={id:"org.hics.Fixture",name:"Application permissions",icon:"application-x-executable",filePath:"/usr/share/applications/org.hics.Fixture.desktop",command:[],comment:"",genericName:""};
      settings.nState.openSubPage(2);
     } else if(root.shots[index].endsWith("-test")){
      const subpages={"dashboard-test":1,"sidebar-test":4,"utilities-test":5,"volumes-test":1};
      settings.nState.openPage(root.shots[index]==="volumes-test"?"audio":"panels");
      settings.nState.openSubPage(subpages[root.shots[index]]);
     } else settings.nState.openPage(root.shots[index]);
    }
    else {
     const details={
      "wallpapers":"wallpaperCatalogue","wallpaper-folder":"wallpaperCatalogue","session-recovery":"saveWorkspace",
      "projects":"saveWorkspace","configuration-history":"checkpointSearch","desktop-profiles":"checkpointSearch",
      "ethernet-detail": "ethernetConnection", "vpn-provider": "hero-AddVpnPage", "vpn-editor": "vpnConnection", "bt-detail": "deviceConnection", "bt-pair": "hero-BluetoothPairing", "network": "internetPath", "windows": "layoutChoices", "region": "formatPreview", "keyboard": "layoutTest", "power": "idleSchedule", "plugins": "extensionFilter", "shell-style": "surfaceSample", "first-steps": "tourProgress", "file-search": "documentQuery", "clipboard": "pinnedOnly", "tablets": "deviceFilter", "input-devices": "deviceFilter",
      "panels":"panelOverview","focus":"focusTimer","presentation":"presentationPreview","media":"lyricsSource","notifications":"notificationPreview","canvas":"canvasPreview","colours":"activePalette","live-wallpapers":"liveBackground","themes":"themeSchedule","session-services":"serviceSearch","autostart":"serviceSearch","app-info":"appIdentity","apps":"installedAppsCatalogue","layout-picker":"layoutCatalogue","wifi-detail":"wifiConnection","vpn-plugins":"vpnSupport","all-networks":"networkSearch","saved-networks":"networkSearch"};
     const extras={"self-healing":"automaticRepairs",services:"monitoringInterval",keyboard:"keyRepeat",bluetooth:"bluetoothTransfers","bt-detail":"devicePolicy",
       "ethernet-detail":"ipAssignment","vpn-editor":"vpnAddressSettings",plugins:"extensionCatalogue"};
     const extra=extras[root.shots[index]];
     if(extra&&!root.check(!!root.named(settings,extra),"missing redesigned section "+extra))return;
     const detail=details[root.shots[index]];
     if(detail){
      const item=root.named(settings,detail);
      // SettingsCatalogue attaches its model on the first frame with valid geometry.
      const waitingForGrid = item?.grid && item.entries.length > 0 && !item.grid.ready;
      if((!item || waitingForGrid) && root.previewAttempts++<6)return;
      if(!root.check(!!item,"missing nested page "+detail))return;
      root.previewAttempts=0;
      if(root.shots[index]==="wallpaper-folder" && !root.check(item.entries.length===96,"wallpaper folder was not loaded"))return;
      if(item.grid && item.entries.length>0){
       if(!root.check(item.grid.count===item.entries.length && item.grid.contentItem.children.length<60,"catalogue "+root.shots[index]+" count="+item.grid.count+" entries="+item.entries.length+" children="+item.grid.contentItem.children.length))return;
      }
     }
     const examples={"panel-clock":"BarClock","panel-launcher":"LauncherPanel","panel-tray":"BarTray","panel-active-window":"BarActiveWindow","panel-status-icons":"BarStatusIcons","panel-workspaces":"BarWorkspaces","panel-options":"TaskbarPanel","dashboard-test":"DashboardPanel","sidebar-test":"SidebarPanel","utilities-test":"UtilitiesPanel","volumes-test":"AppVolumes",mouse:"InputDevicePage",touchpad:"InputDevicePage",cursor:"InputDevicePage",gestures:"InputDevicePage"};
     const example=examples[root.shots[index]];
     if(example){
      const hero=root.named(settings,"hero-"+example);
      const ready=hero?.visible && root.named(hero,"previewArt")?.width>0;
      if(!ready && root.previewAttempts++<6)return;
      if(!root.check(ready,"missing preview "+example))return;
      root.previewAttempts=0;
     }
     if(["panel-clock","panel-tray","touchpad","panel-options","power"].includes(root.shots[index])){
      let pairs=0;
      function measure(item){
       if(!item.visible)return true;
       if(item instanceof ColumnLayout){
        const rows=Array.from(item.children).filter(c=>c.visible && c.height>0 && !(c instanceof Repeater));
        for(let j=1;j<rows.length;++j){
         const a=rows[j-1],b=rows[j];
         const regular=c=>c instanceof ToggleRow || c instanceof GenericSettingRow || c instanceof InfoRow || c instanceof StepperRow;
         if(regular(a)&&regular(b)){
          ++pairs;
          const gap=b.y-a.y-a.height;
          if(!root.check(Math.abs(gap-item.Tokens.spacing.small)<=1,"unequal gap "+gap+" on "+root.shots[index]))return false;
         }
        }
       }
       for(const child of item.children??[])if(!measure(child))return false;
       return true;
      }
      if(!measure(settings)||!root.check(pairs>0,"missing row pairs on "+root.shots[index]))return;
     }
     if(root.shots[index]==="storage"&&Quickshell.env("HICS_TEST_STORAGE_LIFETIME")){
      const page=root.named(settings,"storageSettingsPage");
      if(!root.check(!!page,"storage page is missing"))return;
      page.backend=root.storageFixture;
      if(!root.check(page.drives.length===1&&page.drives[0].volumes.length===2,"storage fixture did not create real partition delegates"))return;
     }
     if(root.shots[index]==="bluetooth"&&Quickshell.env("HICS_TEST_BT_UNAVAILABLE")){
      const power=root.named(settings,"bluetoothPowerToggle");
      if(!root.check(!!power&&power.disabled&&!power.enabled&&!power.checked&&power.subtext.length>0,"missing Bluetooth adapter still offers a working-looking switch"))return;
     }
     if(root.shots[index]==="keyboard"&&Quickshell.env("HICS_TEST_WIDGET")){
      const characters=root.named(settings,"desktopCharacterPicker"),methods=root.named(settings,"desktopInputMethods");
      if(!root.check(!!characters&&!!methods,"text input settings are missing"))return;
      characters.expanded=true;characters.query="HEART";characters.category="symbols";characters.refresh();methods.expanded=true;methods.refresh();
     }
     if(root.shots[index]==="app-info" && !root.check(!!root.named(settings,"desktopApplicationPermissions"),"application permissions page did not load"))return;
     if(root.shots[index]==="statusbar-layout"){
      function panelPage(item){if(item.widgetZone!==undefined && item.allCatalogWidgets!==undefined)return item;for(const child of item.children??[]){const found=panelPage(child);if(found)return found;}return null;}
      const page=panelPage(settings);
      if(!root.check(!!page,"panel widget editor did not load"))return;
      if(!root.panelEdited){
       page.addWidget(0,"clock");page.addWidget(2,"clock");
       if(!root.check([...page.leftWidgets,...page.centerWidgets,...page.rightWidgets].filter(id=>id==="clock").length===1 && page.widgetZone("clock")===2,"moving a widget duplicated it"))return;
       page.addWidget(-1,"notifications");page.reloadZones();
       if(!root.check(page.widgetZone("notifications")===-1 && page.editedBar.entries.values.some(entry=>entry.id==="notifications"&&!entry.enabled),"removed notification widget was resurrected"))return;
       page.saveZones([],[],[]);page.reloadZones();
       if(!root.check(!page.leftWidgets.length&&!page.centerWidgets.length&&!page.rightWidgets.length,"empty panel restored unwanted default widgets"))return;
       page.saveZones(["logo","workspaces"],["clock"],["tray","statusIcons","power"]);
       root.panelEdited=true;
       return;
      }
      if(Math.abs(page.contentChild.implicitHeight-page.flickable.contentHeight)>=2 && ++root.panelAttempts<6)return;
      if(!root.check(Math.abs(page.contentChild.implicitHeight-page.flickable.contentHeight)<2,"panel height not settled "+page.contentChild.implicitHeight+" vs "+page.flickable.contentHeight))return;
      page.flickable.contentY=Math.max(0,page.flickable.contentHeight-page.flickable.height);
     }
     if(root.shots[index]==="app-info"){
      const permissions=root.named(settings,"desktopApplicationPermissions");
      if(permissions){
       const armor=root.named(permissions,"appArmorSettings");
       if(!root.check(!!armor,"AppArmor settings button missing"))return;
       armor.clicked(null);
       if(!root.check(armor.dialog.visible,"AppArmor button did not open its sheet"))return;
       permissions.armor={apparmorActive:true,apparmorServiceEnabled:true,profileFiles:["usr.bin.fixture"],profiles:["fixture (enforce)"]};
       permissions.selectedProfile="usr.bin.fixture";
       permissions.policy={profile:"usr.bin.fixture",sha256:"fixture",localSha256:"fixture",guiSupported:true};
       permissions.restrictions={network:true,camera:false,audio:false,home:false,removable:false};
       const controls=root.named(armor.dialog.body,"appArmorVisualRestrictions");
       if(!root.check(!!controls&&controls.visible,"visual AppArmor controls missing"))return;
      }
     }
     if(root.shots[index]==="presentation"){
      const dnd=Notifs.dnd,idle=IdleInhibitor.enabled;
      Presentation.begin(Quickshell.screens[0].name);
      if(!root.check(Presentation.active&&Presentation.privateOn(Quickshell.screens[0])&&!Presentation.privateOn({name:"other-fixture-output"})&&IdleInhibitor.effectiveEnabled&&!Notifs.shouldShowPopup(),"presentation policy did not activate"))return;
      Presentation.end();
      if(!root.check(!Presentation.active&&Notifs.dnd===dnd&&IdleInhibitor.enabled===idle,"presentation changed persistent preferences"))return;
     }
     if(root.shots[index]==="accounts"){
      function findAccounts(item){
       if(item.draftName!==undefined && item.inspect)return item;
       for(const child of item.children??[]){const match=findAccounts(child);if(match)return match;}
       return null;
      }
      const accounts=findAccounts(settings);
      if(!root.check(!!accounts,"accounts page missing"))return;
      if(!accounts.selected){
       const person={name:"alex",realName:"Alex",path:"test",administrator:true,current:true};
       accounts.snapshot={users:[person]};
       accounts.inspect(person);
       return;
      }
      const role=root.named(settings.Controls.Overlay.overlay,"changeAccountRole");
      if(!root.check(role?.disabled && accounts.lastAdmin,"last admin action unavailable or enabled"))return;
      accounts.selected=null;
     }
     if(root.shots[index]==="clipboard"){
      const history=root.named(settings,"historyResults"),filter=root.named(settings,"historyQuery");
      if(!root.check(!!history && !!filter,"history controls missing"))return;
      if(!root.checkedHistory){
       let page=history.parent;
       while(page && !page.backend)page=page.parent;
       if(!root.check(!!page,"clipboard page missing"))return;
       page.backend=root.historyFixture;
       filter.text="Editor";
       root.checkedHistory=true;
       return;
      }
      if(!root.check(history.count===1 && history.model[0].id==="255" && history.height>0,"search stopped before the end of history"))return;
      filter.text="";
      filter.query="";
     }
     if(root.shots[index]==="assistant"){
      const list=root.named(settings,"conversation");
      if(!root.check(!!list,"conversation missing"))return;
      if(!root.checkedConversation){
       if(Assistant.settingsBusy)return;
       Assistant.messages=Array.from({length:100},(_,i)=>({role:i%2?"assistant":"user",content:"Sample message "+i}));
       root.checkedConversation=true;
       return;
      }
      if(!root.check(list.count===100 && list.contentItem.children.length<60 && list.atYEnd,"long conversation count="+list.count+" delegates="+list.contentItem.children.length+" end="+list.atYEnd+" position="+list.contentY+" height="+list.contentHeight))return;
      Assistant.messages=[];
     }
     if(["input-devices","tablets"].includes(root.shots[index])){
      const guide=root.named(settings,"hardwareGuide");
      const page=guide?.parent?.parent;
      let editor=page;
      while(editor && !editor.pickDevice)editor=editor.parent;
      if(!root.check(!!editor,"missing device editor"))return;
      const tablet=root.shots[index]==="tablets";
      if(!editor.deviceName){editor.pickDevice({kind:tablet?"tablets":"keyboards",name:tablet?"Pen tablet":"USB keyboard"});return;}
      const overlay=settings.Controls.Overlay.overlay;
      const save=root.named(overlay,"saveOverrides");
      if(!root.check(save && !save.disabled,"override form unavailable "+root.shots[index]+" "+save+" "+save?.valid))return;
      if(tablet){
       const size=root.named(overlay,"pair-active_area_size");
       if(!root.check(!!size,"missing pen area"))return;
       size.field.text="12, ";
       if(!root.check(save.disabled,"empty tablet coordinate accepted"))return;
       size.field.text="210, 148";
       if(!root.check(!save.disabled,"valid tablet area rejected"))return;
      }
      editor.deviceName="";
     }
     if(root.shots[index]==="application-rules"){
      function findRulePage(item){if(item.form!==undefined && item.devicesOnly!==undefined)return item;for(const child of item.children??[]){const found=findRulePage(child);if(found)return found;}return null;}
      const page=findRulePage(settings);
      if(!root.check(!!page,"application rule editor did not load"))return;
      page.form={};
      page.pickWindow({address:"0xignored",application:"ShouldNotCreate",title:"Ignored"});
      if(!root.check(Object.keys(page.form).length===0,"picker created a rule outside the editor"))return;
      page.editRule({id:"existing-chatgpt",name:"ChatGPT",application:"AI",mode:"stacking",titlebar:"hide",enabled:false,rounding:12});
      if(!root.check(!!root.named(settings.Controls.Overlay.overlay,"ruleWindowMatcher"),"window picker is not inside the editor"))return;
      page.pickWindow({address:"0xfixture",application:"org.example.Code",title:"Editor",xwayland:true});
      if(!root.check(page.form.id==="existing-chatgpt"&&page.form.name==="ChatGPT"&&page.form.mode==="stacking"&&page.form.titlebar==="hide"&&page.form.enabled===false&&page.form.rounding===12,"window selection changed existing rule properties"))return;
      if(!root.check(page.form.application==="org.example.Code" && page.form.title==="" && !page.form.regex && page.form.matchXwayland===true,"open-window application picker failed"))return;
      page.pickWindow({address:"0xpip",application:"helium",title:"Picture-in-Picture",xwayland:false});
      if(!root.check(page.form.application==="helium" && page.form.title==="Picture-in-Picture" && page.form.matchXwayland===false,"PiP window title selection failed"))return;
      page.pickWindow({address:"0xdialog",application:"helium",title:"Document",initialTitle:"Open File"});
      page.setScope("initial");
      if(!root.check(page.form.initialTitle==="Open File"&&page.form.title==="","initial-title window type selection failed"))return;
      page.pickApplication("helium");
      if(!root.check(!page.selectedWindow&&page.form.title===""&&page.form.initialTitle==="","application selection retained a window-specific match"))return;
      page.form={application:"org.example.Code",name:"Code",mode:"stacking",titlebar:"hide",noShadow:false,rounding:12};
      page.preset("pip");
      if(!root.check(page.form.regex && new RegExp(page.form.application).test("org.example.Code") && !new RegExp(page.form.application).test("orgXexampleXCode") && page.form.pin,"PiP preset changed literal application matching"))return;
      page.form={application:"Code",name:"Code",mode:"stacking",titlebar:"hide",noShadow:false,rounding:12};
     }
     root.pendingCapture=true;
     Qt.callLater(()=>settings.grabToImage(result=>{
      if(!root.check(result.saveToFile("/tmp/hics-settings-"+root.shots[index]+".png"),"failed to save "+root.shots[index]))return;
      root.pendingCapture=false;
     }));
    }
   } else {
    const step=root.phase-root.shots.length*2;
    if(step===0){fixture.visible=true;fixture.nState.searchTarget="designAdvancedField";fixture.searchAttempts=0;fixture.searchRetry.restart();}
    if(step===1){
     if(!root.check(advanced.expanded,"search did not expand advanced controls"))return;
     if(!root.check(field.value==="Preserved","disclosure lost field data"))return;
     if(!fixture.revealSearchTarget() && root.layoutAttempts++<8)return;
     if(!root.check(fixture.searchHighlight===field,"missing search highlight"))return;
     lateRows.Layout.preferredHeight=640;
     root.layoutAttempts=0;
    }
    if(step===2 && !root.narrow){
     const outline=root.named(fixture,"settingsSearchOutline");
     const row=field.mapToItem(fixture.flickable,0,0);
     if(!root.check(outline?.visible && Math.abs(outline.mapToItem(field,0,0).y)<1 &&
       row.y>=0 && row.y+field.height<=fixture.flickable.height+1,"late rows displaced the highlighted setting"))return;
     fixture.flickable.contentY=0;
     lateRows.Layout.preferredHeight=100;
     root.narrow=true;
     return;
    }
    if(step===2 && !root.check(!fixture.searchHighlight && Math.abs(fixture.flickable.contentY)<1,"delayed search took over scrolling"))return;
    if(step===2){const fits=field.width<360 && field.field.width>100 && field.field.width<=field.width;if(!fits&&root.layoutAttempts++<10)return;if(!root.check(fits,"narrow field exceeds card bounds: "+field.width+" / "+field.field.width+" ancestors "+[field.parent,field.parent?.parent,field.parent?.parent?.parent,advanced,fixture.contentChild,fixture].map(item=>item?String(item)+":"+item.width+":"+item.visible+":"+item.implicitHeight:"null").join("; ")))return;advanced.changeExpansion(false);}
    if(step===3){if(!root.check(!advanced.expanded && field.value==="Preserved","collapse mutated settings"))return;advanced.changeExpansion(true);root.controlledExpanded=false;if(!root.check(!advanced.expanded,"disclosure broke the external model binding"))return;advanced.changeExpansion(true);GlobalConfig.appearance.highContrast=true;}
    if(step===4){if(!root.check(advanced.expanded,"reduce-motion disclosure did not finish"))return;fixture.grabToImage(result=>{result.saveToFile("/tmp/hics-settings-narrow.png");fixture.visible=false;settings.nState.openPage("network");settings.nState.openPage("audio");settings.nState.openPage("dock");});}
    if(step===5){
     function find(item){if(item.pageIcon==="dock_to_bottom" && item.title)return true;for(const child of item.children??[])if(find(child))return true;return false;}
     if(!root.check(find(settings),"rapid navigation attached a stale page"))return;
     settings.grabToImage(result=>{result.saveToFile("/tmp/hics-settings-narrow-navigation.png");console.log("SETTINGS_DESIGN_OK");Qt.quit();});
    }
   }
   root.phase++;
  }
 }
}''')
    if os.environ.get('HICS_TEST_STORAGE_LIFETIME'):
        p=base/'shell/shell.qml';qml=p.read_text().replace(' property int phase:0',''' property QtObject storageFixture: QtObject {
  property bool busy:false
  property string error:""
  property var state:({volumes:[
   {path:"/fixture/root",device:"/dev/fixture1",model:"Fixture disk",drivePath:"/fixture/drive",driveSize:21474836480,size:10737418240,total:10737418240,free:5368709120,mountPoint:"/",ssd:true},
   {path:"/fixture/data",device:"/dev/fixture2",model:"Fixture disk",drivePath:"/fixture/drive",driveSize:21474836480,size:10737418240,total:10737418240,free:8589934592,mountPoint:"/home",ssd:true}
  ]})
  function reload(){}
 }
 property int phase:0''',1);p.write_text(qml)
    if os.environ.get('HICS_TEST_WIDGET'):
        qml=(base/'shell/shell.qml').read_text()
        qml=qml.replace('import qs.modules.nexus\n','import qs.modules.nexus\nimport Hyprstack.Services\nimport qs.modules.bar.components\nimport qs.modules.bar.popouts as BarPopouts\n')
        qml=qml.replace(' property int phase:0',' property int phase:0\n property int widgetPhase:0\n property bool widgetDone:false')
        qml=qml.replace(' function check(value,message)',''' FloatingWindow {
  visible:true;implicitWidth:700;implicitHeight:200;color:Colours.palette.m3surface
  StatusIcons {id:statusWidget;anchors.centerIn:parent}
 }
 BarPopouts.PopoutState {id:operationPopouts;screen:Quickshell.screens[0]}
 FloatingWindow {
  visible:popupTest.active;implicitWidth:450;implicitHeight:600;color:Colours.palette.m3surface
  Loader {id:popupTest;active:false;anchors.fill:parent;sourceComponent:BarPopouts.Operations {popouts:operationPopouts}}
 }
 Timer {
  interval:400;repeat:true;running:!root.widgetDone
  onTriggered:{
   const phase=root.widgetPhase++;
   if(phase===0){GlobalConfig.utilities.operations.completedSeconds=1;GlobalConfig.utilities.operations.autoShow=true;GlobalConfig.utilities.operations.retainErrors=true;DesktopJobs.acknowledge();}
   if(phase===1)DesktopJobs.report("widget-fixture","transfer.copy","running",0.4);
   if(phase===2){if(!root.check(BackgroundOperations.visible&&BackgroundOperations.active.length===1&&Math.abs(BackgroundOperations.progress-0.4)<0.01,"automatic operations indicator did not show progress"))return;statusWidget.grabToImage(result=>result.saveToFile("/tmp/hics-operations-widget.png"));}
   if(phase===3)DesktopJobs.report("widget-fixture","transfer.copy","completed",1);
   if(phase===7){if(!root.check(!BackgroundOperations.visible,"completed operations indicator did not expire"))return;DesktopJobs.report("widget-error","transfer.send","running",0.2);}
   if(phase===8)DesktopJobs.report("widget-error","transfer.send","failed",0.2,"fixture failure");
   if(phase===10){if(!root.check(BackgroundOperations.visible&&BackgroundOperations.errors===1,"failed operation did not remain visible"))return;popupTest.active=true;}
   if(phase===11){if(!root.check(BackgroundOperations.openCount===1&&BackgroundOperations.visible&&popupTest.item.implicitHeight>0,"operations popout did not retain its anchor while reviewed"))return;popupTest.item.grabToImage(result=>{result.saveToFile("/tmp/hics-operations-popout.png");popupTest.active=false;});}
   if(phase===13){if(!root.check(!BackgroundOperations.visible,"reviewed error indicator did not disappear"))return;root.widgetDone=true;console.log("OPERATIONS_WIDGET_OK");}
  }
 }
 function check(value,message)''')
        qml=qml.replace('settings.grabToImage(result=>{result.saveToFile("/tmp/hics-settings-narrow-navigation.png");console.log("SETTINGS_DESIGN_OK");','if(!root.check(root.widgetDone,"widget checks did not complete"))return;settings.grabToImage(result=>{result.saveToFile("/tmp/hics-settings-narrow-navigation.png");console.log("SETTINGS_DESIGN_OK");')
        (base/'shell/shell.qml').write_text(qml)
    if os.environ.get('HICS_TEST_WIDGET'):
        p=base/'shell/shell.qml';qml=p.read_text().replace('import Hyprstack.Services\n','import Hyprstack.Services\nimport Hyprstack\nimport Quickshell.Io\n',1)
        qml=qml.replace(' property int phase:0',' property bool featuresDone:false\n property var savedComfort:({})\n property bool savedDnd:false\n property bool savedIdle:false\n property int phase:0',1)
        qml=qml.replace('   if(!root.hierarchyDone){','   if(!root.featuresDone)return;\n   if(!root.hierarchyDone){',1)
        qml=qml.replace(' function named(item,name)',''' Process {id:plainReader;command:["wl-paste","--no-newline","--type","text/plain"];stdout:StdioCollector {id:plainResult}}
 Process {id:plainProvider;command:["wl-copy","--type","text/plain;charset=utf-8"];stdinEnabled:true;onStarted:{write("Plain café fixture");stdinEnabled=false;}}
 QtObject {id:layoutKeyboard;property string layout:"us,ru";property var lastIpcObject:({active_layout_index:0,variant:""})}
 QtObject {id:layoutExtras;function request(command,callback){const index=Number(command.split(" ").pop());layoutKeyboard.lastIpcObject={active_layout_index:index,variant:""};layoutHypr.kbLayoutFull=index===0?"English":"Russian";callback(true,"ok");}}
 QtObject {id:layoutHypr;property var keyboard:layoutKeyboard;property var extras:layoutExtras;property string kbLayout:"us";property string kbLayoutFull:"English";property var activeToplevel:({lastIpcObject:{class:"FixtureA"}})}
 Timer {
  property int step:0
  interval:400;repeat:true;running:!root.featuresDone
  onTriggered:{
   const phase=step++;
   if(phase===0){
    root.savedDnd=Notifs.dnd;root.savedIdle=IdleInhibitor.enabled;
    root.savedComfort={applicationLayouts:GlobalConfig.utilities.comfort.applicationLayouts,quietDuringCalls:GlobalConfig.utilities.comfort.quietDuringCalls,cursorLocatorSeconds:GlobalConfig.utilities.comfort.cursorLocatorSeconds,settingsPins:Array.from(GlobalConfig.utilities.comfort.settingsPins)};
    DesktopJobs.request("comfort.focus-start",{minutes:1,quiet:true,keepAwake:true});
   }
   if(phase===1){if(!root.check(Comfort.focusing&&Comfort.quiet&&IdleInhibitor.effectiveEnabled&&!Notifs.shouldShowPopup()&&root.named(statusWidget,"focusTimerIndicator").visible,"focus policy or panel timer did not activate"))return;DesktopJobs.request("comfort.focus-pause",{});}
   if(phase===2){if(!root.check(!!Comfort.focus.paused&&!Comfort.focusing&&Notifs.dnd===root.savedDnd,"pausing focus changed persistent settings"))return;DesktopJobs.request("comfort.focus-resume",{});}
   if(phase===3){if(!root.check(Comfort.focusing&&Notifs.shouldShowPopup(true),"resumed focus or its break reminder policy failed"))return;DesktopJobs.request("comfort.awake",{minutes:30});DesktopJobs.request("comfort.focus-stop",{});}
   if(phase===4){if(!root.check(Comfort.awake&&!Comfort.focusing&&IdleInhibitor.enabled===root.savedIdle,"focus stop destroyed an independent temporary wake lock"))return;DesktopJobs.request("comfort.awake",{minutes:0});GlobalConfig.utilities.comfort.quietDuringCalls=true;Comfort.recordingStreams=[{}];}
   if(phase===5){if(!root.check(Comfort.callActive&&!Notifs.shouldShowPopup()&&Notifs.dnd===root.savedDnd,"automatic recording quiet mode changed user DND"))return;Comfort.recordingStreams=[];ApplicationLayouts.backend=layoutHypr;GlobalConfig.utilities.comfort.applicationLayouts=true;ApplicationLayouts.focus();}
   if(phase===6){if(!root.check(!Comfort.callActive&&!Comfort.awake,"temporary policies did not stop"))return;layoutKeyboard.lastIpcObject={active_layout_index:1,variant:""};layoutHypr.kbLayoutFull="Russian";}
   if(phase===7){layoutHypr.activeToplevel={lastIpcObject:{class:"FixtureB"}};}
   if(phase===8){layoutKeyboard.lastIpcObject={active_layout_index:0,variant:""};layoutHypr.kbLayoutFull="English";}
   if(phase===9){layoutHypr.activeToplevel={lastIpcObject:{class:"FixtureA"}};}
   if(phase===10){if(!root.check(layoutKeyboard.lastIpcObject.active_layout_index===1&&ApplicationLayouts.memory.FixtureB===0,"per-application keyboard layout restoration failed"))return;GlobalConfig.utilities.comfort.applicationLayouts=false;ApplicationLayouts.backend=Hypr;CursorLocator.show();}
   if(phase===11){if(!root.check(!!CursorLocator.output,"native pointer locator did not map an output"))return;GlobalConfig.utilities.comfort.cursorLocatorSeconds=1;CursorLocator.show();const device={address:"battery-fixture",name:"Fixture headset",connected:true,batteryAvailable:true,battery:0.1};Comfort.checkBattery(device);const count=Toaster.toasts.length;Comfort.checkBattery(device);if(!root.check(Toaster.toasts.length===count,"Bluetooth battery warning repeated without recharging"))return;device.battery=0.9;Comfort.checkBattery(device);if(!root.check(!Comfort.warnedBatteries[device.address],"recharging did not rearm the battery reminder"))return;}
   if(phase===12){settings.nState.openPage("audio");}
   if(phase===13){const pin=root.named(settings,"settingsPinButton");if(!root.check(!!pin,"settings pin control is missing"))return;GlobalConfig.utilities.comfort.settingsPins=[];pin.clicked();}
   if(phase===14){if(!root.check(GlobalConfig.utilities.comfort.settingsPins.includes("audio")&&!CursorLocator.output,"pinning or automatic pointer highlight expiry failed"))return;settings.nState.openSection("home");}
   if(phase===15){if(!root.check(!!root.named(settings,"settings-link-audio"),"pinned page did not appear on settings home"))return;for(const key of Object.keys(root.savedComfort))GlobalConfig.utilities.comfort[key]=root.savedComfort[key];Comfort.recordingStreams=Qt.binding(()=>Audio.microphoneStreams);plainProvider.running=true;}
   if(phase===16){DesktopJobs.request("comfort.plain-text",{},value=>{if(!root.check(!value.error,"native clipboard conversion failed: "+value.error))return;});}
   if(phase===17){plainReader.running=true;}
   if(phase===18){if(!root.check(DesktopJobs.available&&plainResult.text==="Plain café fixture","clipboard conversion failed to preserve Unicode text"))return;root.featuresDone=true;console.log("DESKTOP_COMFORT_OK");}
  }
 }
 function named(item,name)''',1)
        p.write_text(qml)
    # Timer searchRetry is intentionally private to PageBase; call the public
    # reveal routine repeatedly once the new page has settled instead.
    p=base/'shell/shell.qml';p.write_text(p.read_text().replace('fixture.searchAttempts=0;fixture.searchRetry.restart();','fixture.revealSearchTarget();'))
    if os.environ.get('HICS_TEST_PANEL_CONTROLS'):
        (base/'shell/shell.qml').write_text((ROOT/'tests/fixtures/panel-controls.qml').read_text())
    if os.environ.get('HICS_TEST_RECOVERY'):
        stub=base/'recovery-stub.py'
        stub.write_text('import json,sys,time\nprint(json.dumps({"startupCheckpoint":{"available":True},"pending":{"token":"fixture","deadline":time.time()+30} if sys.argv[1]=="restore" else {},"restarting":sys.argv[1]=="resume"}))\n')
        fixture=(ROOT/'shell/recovery/shell.qml').read_text()
        if os.environ.get('HICS_TEST_RECOVERY_LOCALE')=='ru':fixture=fixture.replace('Qt.locale().name.startsWith("ru")','true')
        fixture=fixture.replace('Component.onCompleted: invoke("status")','Component.onCompleted: {root.helperCommand=["python3",'+json.dumps(str(stub))+'];root.invoke("status");}')
        checks="""
 property int phase:0
 function named(item,name){if(item.objectName===name)return item;for(const child of item.children??[]){const found=named(child,name);if(found)return found;}return null;}
 Timer {interval:350;running:true;repeat:true;onTriggered:{
  if(worker.running)return;
  if(root.phase===0){if(!root.data.startupCheckpoint?.available)throw new Error("Missing startup checkpoint");root.named(recoveryContent,"restoreStartup").clicked();if(!root.confirmation)throw new Error("Recovery must require review");}
  if(root.phase===1)root.named(recoveryContent,"restoreStartup").clicked();
  if(root.phase===2){if(!root.data.pending?.token||root.remaining<1||root.remaining>30)throw new Error("No timed guarded restore");recoveryContent.grabToImage(result=>result.saveToFile("/tmp/hics-recovery-mode.png"));root.named(recoveryContent,"resumeStartup").clicked();}
  if(root.phase===3){if(!root.data.restarting)throw new Error("Resume missing");console.log("SETTINGS_DESIGN_OK RECOVERY_MODE_OK");Qt.quit();}
  root.phase++;
 }}
"""
        fixture=fixture[:fixture.rfind('}')]+checks+'}\n'
        (base/'shell/shell.qml').write_text(fixture)
        (base/'config/hics/shell.json').write_bytes(b'{intentionally broken')
    if os.environ.get('HICS_TEST_FONT_RENDERING'):
        fixture=(ROOT/'tests/fixtures/font-rendering.qml').read_text()
        if os.environ['HICS_TEST_FONT_RENDERING']=='narrow':fixture=fixture.replace('implicitWidth: 1000','implicitWidth: 560')
        fixture=fixture.replace('/tmp/hics-icon-policy-',str(base/'icon-policy-'))
        (base/'shell/shell.qml').write_text(fixture)
    if os.environ.get('HICS_TEST_CPU_SENSOR'):
        (base/'shell/shell.qml').write_text((ROOT/'tests/fixtures/cpu-sensor.qml').read_text())
    if os.environ.get('HICS_TEST_GPU_SENSOR'):
        (base/'shell/shell.qml').write_text((ROOT/'tests/fixtures/gpu-sensor.qml').read_text())
        helpers=base/'sensor-helpers';helpers.mkdir()
        helper=helpers/'hics-gpu-monitor'
        helper.write_text('#!'+sys.executable+'\nimport sys,json\ni=0\nfor line in sys.stdin:\n print(json.dumps({"requestId":line.strip().rsplit(" ",1)[-1],"available":True,"usage":25+min(i,3),"temperature":[43,0,-1,37][min(i,3)],"cpuTemperature":-1}),flush=True);i+=1\n')
        helper.chmod(0o700)
        for executable,body in [('nvidia-smi','exit 1'),('glxinfo','echo "Device: Fixture graphics"'),('lspci','exit 1')]:
            path=helpers/executable;path.write_text('#!/bin/sh\n'+body+'\n');path.chmod(0o700)
    if os.environ.get('HICS_TEST_SCALING'):
        (base/'config/hics/shell.json').write_text('{"appearance":{"reducedMotion":true,"font":{"hinting":"none"}}}')
        (base/'shell/shell.qml').write_text((ROOT/'tests/fixtures/scaling-quality.qml').read_text())
    (base/'compositor.lua').write_text('hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\n')
    env=dict(os.environ,AQ_BACKEND='wayland',XDG_CONFIG_HOME=str(base/'config'),XDG_STATE_HOME=str(base/'state'),XDG_DATA_HOME=str(base/'data'),XDG_CACHE_HOME=str(base/'cache'))
    env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
    if os.environ.get('HICS_TEST_RECOVERY'):env['FONTCONFIG_FILE']=str(ROOT/'shell/recovery/fonts.conf')
    runtime_env=snapshot_qml_runtime(ROOT,base)
    compositor=None
    desktop_daemon=None
    fixture_bus=None
    private_bus=None
    try:
        # No activation directories: UI tests cannot start host user services.
        home=base/'home';home.mkdir()
        walls=home/'pictures'
        (walls/'fixture').mkdir(parents=True)
        shutil.copyfile(ROOT/'shell/assets/hics-mascot.png',walls/'hics.png')
        for number in range(96):
            shutil.copyfile(ROOT/'shell/assets/dino.png',walls/'fixture'/f'dino-{number:02}.png')
        env['HYPRSTACK_WALLPAPERS_DIR']=str(walls)
        bus_config=base/'bus.conf'
        bus_config.write_text('<busconfig><type>session</type><listen>unix:path='+str(base/'session-bus')+'</listen><auth>EXTERNAL</auth><policy context="default"><allow own="*"/><allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>')
        private_bus=subprocess.Popen(['dbus-daemon','--nofork','--print-address=1','--config-file='+str(bus_config)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        assert select.select([private_bus.stdout],[],[],3)[0], 'Private test bus did not start'
        address=private_bus.stdout.readline().strip();assert address.startswith('unix:'),address
        env.update(HOME=str(home),DBUS_SESSION_BUS_ADDRESS=address,DBUS_SYSTEM_BUS_ADDRESS='unix:path='+str(base/'absent-system'),PIPEWIRE_REMOTE='hics-fixture-absent',PULSE_SERVER='unix:'+str(base/'absent-pulse'))
        if os.environ.get('HICS_TEST_GPU_SENSOR'):
            env.update(HICS_HELPER_DIR=str(helpers),PATH=str(helpers)+os.pathsep+env.get('PATH',''))
        log=(base/'compositor.log').open('w');compositor=subprocess.Popen(['Hyprland','--config',str(base/'compositor.lua')],env=env,stdout=log,stderr=subprocess.STDOUT)
        instance=None
        for _ in range(80):
            instance=next((i for i in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if i['pid']==compositor.pid),None)
            if instance:break
            time.sleep(.1)
        assert instance,'No nested compositor'
        resize_nested_compositor(compositor.pid)
        env.update(WAYLAND_DISPLAY=instance['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=instance['instance'],QT_QPA_PLATFORM='wayland')
        env.update(runtime_env)
        if os.environ.get('HICS_TEST_NATIVE_DESKTOP'):
            fixture_bus=subprocess.Popen([sys.executable,str(ROOT/'tests/mock_desktop_jobs_bus.py')],env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
            assert select.select([fixture_bus.stdout],[],[],3)[0] and fixture_bus.stdout.readline().strip()=='ready','Private desktop fixture did not start'
            shutil.copy2(ROOT/'build/native/desktop/hics-desktopd',base/'hics-desktopd')
            desktop_daemon=subprocess.Popen([str(base/'hics-desktopd')],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            for _ in range(100):
                owner=subprocess.check_output(['gdbus','call','--session','--dest','org.freedesktop.DBus','--object-path','/org/freedesktop/DBus','--method','org.freedesktop.DBus.NameHasOwner','org.hics.Desktop1'],env=env,text=True)
                if 'true' not in owner:
                    time.sleep(.03)
                    continue
                ready=subprocess.run(['gdbus','call','--session','--dest','org.hics.Desktop1','--object-path','/org/hics/Desktop1','--method','org.hics.Desktop1.Status'],env=env,capture_output=True,text=True)
                if ready.returncode==0:break
                time.sleep(.05)
            assert ready.returncode==0,'Nested desktop daemon not ready'
            for operation in ['diagnostics.check','unknown.fixture']:
                subprocess.run(['gdbus','call','--session','--dest','org.hics.Desktop1','--object-path','/org/hics/Desktop1','--method','org.hics.Desktop1.Start',operation,'{}'],env=env,capture_output=True,check=True)
        result=run_snapshot_qml(['/usr/share/hics/qs/bin/hics-qs','-p',str(base/'shell')],env,ROOT/'build',155)
        output=result.stdout+result.stderr
        (Path('/tmp/hics-settings-design-render.log')).write_text(output)
        assert result.returncode==0 and 'SETTINGS_DESIGN_OK' in output,output[-7000:]
        if os.environ.get('HICS_TEST_FONT_RENDERING'):
            from PIL import Image
            images=[Image.open(base/f'icon-policy-{index}.png').convert('RGBA') for index in range(8)]
            assert all(image.size==images[0].size and image.tobytes()==images[0].tobytes() for image in images), 'Text rendering preferences changed the icon raster'
        # Qt destroys global menu contexts after Qt.quit; only reject live UI warnings.
        live=output.split('SETTINGS_DESIGN_OK')[0]
        assert not any('accessed without a screen set on ToolTip' in line for line in live.splitlines()),live[:7000]
        assert not any(s in live for s in ('TypeError:','ReferenceError:','Binding loop','Cannot assign','Unable to assign','Detected anchors on an item that is managed by a layout')),live[-7000:]
        if os.environ.get('HICS_TEST_CPU_SENSOR'):
            print('PASS: real dashboard card distinguishes absent, zero and valid temperature without an indefinite progress animation')
        elif os.environ.get('HICS_TEST_GPU_SENSOR'):
            print('PASS: real GPU backend/helper and dashboard show valid, zero, lost and recovered temperature')
        else:
            print('PASS: live settings screenshots, searchable disclosure, narrow forms, reduced motion, high contrast and rapid navigation')
    finally:
        if desktop_daemon:
            desktop_daemon.terminate()
            try:desktop_daemon.wait(timeout=5)
            except subprocess.TimeoutExpired:desktop_daemon.kill();desktop_daemon.wait()
        if compositor:
            compositor.terminate()
            try:compositor.wait(timeout=5)
            except subprocess.TimeoutExpired:compositor.kill();compositor.wait()

        if fixture_bus and fixture_bus.poll() is None:
            fixture_bus.terminate()
            try:fixture_bus.wait(timeout=5)
            except subprocess.TimeoutExpired:fixture_bus.kill();fixture_bus.wait()
        if private_bus and private_bus.poll() is None:
            private_bus.terminate()
            try:private_bus.wait(timeout=5)
            except subprocess.TimeoutExpired:private_bus.kill();private_bus.wait()
