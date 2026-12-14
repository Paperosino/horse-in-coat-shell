pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services
import qs.modules.nexus.common
PageBase {
 id:root;title:Tr.tr("First steps");pageIcon:"explore"
 readonly property int resumeIndex: Math.max(0, Math.min(Onboarding.steps.length - 1, Onboarding.data.settings.step ?? 0))
 SettingsColumn {
  width:root.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
  SettingsHero {
   id: tour
   objectName: "tourProgress"
   visible: !root.compactHeader
   heading: Onboarding.steps[root.resumeIndex]?.title ?? Tr.tr("First steps")
   hint: Tr.tr("Step %1 of %2").arg(root.resumeIndex + 1).arg(Onboarding.steps.length)
   warm: true
   illustration: Item {
    MaterialIcon {
     anchors.centerIn: parent
     text: Onboarding.steps[root.resumeIndex]?.icon ?? "explore"
     color: tour.ink
     fontStyle: Tokens.font.icon.extraLarge
    }
    Row {
     anchors.horizontalCenter: parent.horizontalCenter
     anchors.bottom: parent.bottom
     spacing: 3 * Tokens.scale
     Repeater {
      model: Onboarding.steps.length
      Rectangle {
       required property int index
       width: (index === root.resumeIndex ? 18 : 6) * Tokens.scale
       height: 6 * Tokens.scale
       radius: height / 2
       color: tour.ink
       opacity: index <= root.resumeIndex ? 1 : 0.3
      }
     }
    }
   }
  }
  SettingsCard {
   title:Tr.tr("Find your way around hics");description:Tr.tr("Replay the introduction, revisit initial setup or jump to a particular topic. Skipping never prevents you from using the desktop.");icon:"explore"
   ActionGrid {
       columns: root.resumeIndex > 0 && width >= 560 * Tokens.scale ? 2 : 1
       RowButton {Layout.fillHeight:true;Layout.preferredWidth:1;text:Tr.tr("Start the introduction");icon:"play_arrow";onClicked:Onboarding.open()}
       RowButton {Layout.fillHeight:true;Layout.preferredWidth:1;visible:root.resumeIndex>0;text:Tr.tr("Resume from the last step");subtext:Onboarding.steps[root.resumeIndex]?.title??"";icon:"play_arrow";onClicked:Onboarding.open(root.resumeIndex)}
   }
   ToggleRow {text:Tr.tr("Show setup on the next launch");checked:Onboarding.data.settings.autoShow??false;onToggled:Onboarding.configure({autoShow:checked})}
   ToggleRow {text:Tr.tr("Play recorded demonstrations");checked:Onboarding.data.settings.showDemos??true;onToggled:Onboarding.configure({showDemos:checked})}
   NavRow {
    text:Tr.tr("Reduce motion")
    icon:"accessibility_new"
    subtext:Tr.tr("Disable shell transitions and animated interaction effects")
    onClicked:root.nState.openSetting("accessibility", "reduceMotion")
   }
  }
  SettingsCard {
   title:Tr.tr("Explore a topic");icon:"school"
   ActionGrid {
       Repeater {model:Onboarding.steps;RowButton {required property var modelData;Layout.fillHeight:true;Layout.preferredWidth:1;required property int index;text:modelData.title;subtext:modelData.description;icon:modelData.icon;onClicked:Onboarding.open(index)}}
   }
  }
 }
}
