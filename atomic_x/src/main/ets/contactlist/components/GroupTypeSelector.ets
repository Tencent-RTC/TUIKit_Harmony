import { BackButton, ThemeState } from '../../basecomponent/Index';
import common from '@ohos.app.ability.common';
import Want from '@ohos.app.ability.Want';
import { BusinessError } from '@ohos.base';

export enum GroupType {
  WORK = 'Work',
  PUBLIC = 'Public',
  MEETING = 'Meeting',
  AVCHATROOM = 'AVChatRoom',
  COMMUNITY = 'Community'
}

interface GroupTypeOption {
  type: GroupType;
  title: string | Resource;
  description: string | Resource;
  isSelected: boolean;
}

export interface GroupTypeSelection {
  type: GroupType;
  title: string | Resource;
  description: string | Resource;
}

export interface GroupTypeSelectorParams {
  selectedType: GroupType;
  onCancel?: () => void;
  onSelect?: (selection: GroupTypeSelection) => void;
}

@Component
export struct GroupTypeSelector {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @Prop selectedType: GroupType = GroupType.WORK;
  onCancel?: () => void;
  onSelect?: (selection: GroupTypeSelection) => void;
  private groupTypeOptions: GroupTypeOption[] = [];

  aboutToAppear() {

    this.groupTypeOptions = this.getGroupTypeOptions();

    this.groupTypeOptions.forEach(option => {
      option.isSelected = option.type === this.selectedType;
    });
  }

  build() {
    Column() {
      this.TitleBarBuilder()

      Scroll() {
        Column() {
          Column() {
            ForEach(this.groupTypeOptions, (option: GroupTypeOption, index: number) => {
              this.GroupTypeOptionBuilder(option, index)
            })
          }
          .width('100%')
          .backgroundColor(this.themeState.colors.bgColorOperate)

          Row() {
            Text($r('app.string.group_type_doc_prefix'))
              .fontSize(14)
              .fontColor(this.themeState.colors.textColorSecondary)
            Text($r('app.string.group_type_doc_link'))
              .fontSize(14)
              .fontColor(this.themeState.colors.textColorLink)
              .onClick(() => {
                let context = getContext(this) as common.UIAbilityContext;
                let wantInfo: Want = {
                  action: 'ohos.want.action.viewData',
                  entities: ['entity.system.browsable'],
                  uri: 'https://cloud.tencent.com/product/im'
                }
                context.startAbility(wantInfo).then(() => {
                }).catch((err: BusinessError) => {
                })
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        }
        .width('100%')
        .constraintSize({ minHeight: '100%' })
        .justifyContent(FlexAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorTopBar)
  }

  @Builder
  TitleBarBuilder() {
    Stack() {
      Row() {
        BackButton({
          leadingInset: 0,
          buttonHeight: 44,
          onBack: () => {
            if (this.onCancel) {
              this.onCancel();
            }
          }
        })
      }
      .width('100%')
      .height(44)
      .alignItems(VerticalAlign.Center)

      Text($r('app.string.select_group_type_title'))
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
    }
    .width('100%')
    .height(44)
    .padding({ left: 12, right: 16 })
    .backgroundColor(this.themeState.colors.bgColorTopBar)
  }

  @Builder
  GroupTypeOptionBuilder(option: GroupTypeOption, index: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        Column({ space: 6 }) {
          Text(option.title)
            .fontSize(17)
            .fontColor(this.themeState.colors.textColorPrimary)
            .alignSelf(ItemAlign.Start)

          Text(option.description)
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorSecondary)
            .textAlign(TextAlign.JUSTIFY)
            .lineHeight(20)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Row() {
          if (option.isSelected) {
            Image($rawfile('contactlist/ic_check.svg'))
              .width(20)
              .height(20)
              .fillColor(this.themeState.colors.checkboxColorSelected)
          }
        }
        .width(22)
        .margin({ left: 12 })
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .padding(16)
      .alignItems(VerticalAlign.Top)

      if (index > 0) {
        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor(this.themeState.colors.strokeColorSecondary)
      }
    }
    .width('100%')
    .onClick(() => {
      this.groupTypeOptions.forEach(opt => {
        opt.isSelected = opt.type === option.type;
      });

      if (this.onSelect) {
        this.onSelect({
          type: option.type,
          title: option.title,
          description: option.description
        });
      }
    })
  }

  private getGroupTypeOptions(): GroupTypeOption[] {
    return [
      {
        type: GroupType.WORK,
        title: $r('app.string.group_type_work_title'),
        description: $r('app.string.group_type_work_description'),
        isSelected: false
      },
      {
        type: GroupType.PUBLIC,
        title: $r('app.string.group_type_public_title'),
        description: $r('app.string.group_type_public_description'),
        isSelected: false
      },
      {
        type: GroupType.MEETING,
        title: $r('app.string.group_type_meeting_title'),
        description: $r('app.string.group_type_meeting_description'),
        isSelected: false
      },
      {
        type: GroupType.COMMUNITY,
        title: $r('app.string.group_type_community_title'),
        description: $r('app.string.group_type_community_description'),
        isSelected: false
      }
    ];
  }
} 