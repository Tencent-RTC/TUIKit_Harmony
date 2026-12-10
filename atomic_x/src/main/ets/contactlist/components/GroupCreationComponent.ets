import { Avatar, AvatarContentType, AvatarSize, BackButton, ThemeState, Toast } from '../../basecomponent/Index';
import { ContactInfo } from '@tencentcloud/atomicxcore';
import { GroupCreateParams, GroupStore } from '@tencentcloud/atomicxcore';
import { GroupType as CoreGroupType } from '@tencentcloud/atomicxcore';
import { GroupType, GroupTypeSelection, GroupTypeSelector } from './GroupTypeSelector';
import { CreateGroupCompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';

export { GroupType };

export interface GroupCreationParams {
  selectedContacts: ContactInfo[];
  onCancel?: () => void;
  onCreate?: (groupInfo: GroupInfo) => void;
}

export interface GroupInfo {
  groupName: string;
  groupID: string;
  groupType: GroupType;
  avatarUrl: string;
  selectedPortraitIndex: number;
  selectedContacts: ContactInfo[];
}

@Component
export struct GroupCreationComponent {
  private static readonly RESERVED_GROUP_ID_PREFIX: string = '@TGS#';
  private static readonly COMMUNITY_GROUP_ID_PREFIX: string = '@TGS#_';
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @Prop selectedContacts: ContactInfo[] = [];
  onCancel?: () => void;
  onCreate?: (groupInfo: GroupInfo) => void;
  @State groupName: string = '';
  @State groupID: string = '';
  @State groupType: GroupType = GroupType.WORK;
  @State groupTypeTitle: string | Resource = $r('app.string.group_type_work_title');
  @State groupTypeDescription: string | Resource = $r('app.string.group_type_work_description');
  @State selectedPortraitIndex: number = 0;
  @State showGroupTypeSelector: boolean = false;
  @State showPortraitGrid: boolean = false;
  private groupStore: GroupStore = GroupStore.shared;

  aboutToAppear() {
    if (this.portraitOptions.length > 0) {
      this.selectedPortraitIndex = Math.floor(Math.random() * this.portraitOptions.length);
    }

    if (this.selectedContacts.length > 0) {
      const names = this.selectedContacts.slice(0, 3).map(contact =>
      contact.nickname || contact.userID
      );
      this.groupName = names.join(', ');
      if (this.selectedContacts.length > 3) {
        this.groupName += `...`;
      }
    }
  }

  build() {
    Stack() {
      if (this.showGroupTypeSelector) {
        GroupTypeSelector({
          selectedType: this.groupType,
          onCancel: () => {
            this.showGroupTypeSelector = false;
          },
          onSelect: (selection: GroupTypeSelection) => {
            this.groupType = selection.type;
            this.groupTypeTitle = selection.title;
            this.groupTypeDescription = selection.description;
            this.showGroupTypeSelector = false;
          }
        })
      } else {
        Column() {
          this.TitleBarBuilder()

          Scroll() {
            Column() {
              Column() {
                this.GroupNameInputBuilder()
                this.FieldDividerBuilder()
                this.GroupIDInputBuilder()
                this.FieldDividerBuilder()
                this.GroupPortraitSelectorBuilder()
                this.FieldDividerBuilder()
                this.GroupTypeSelectorBuilder()
              }
              .width('100%')
              .backgroundColor(this.themeState.colors.bgColorOperate)

              this.ParticipantsDisplayBuilder()
            }
            .width('100%')
            .constraintSize({ minHeight: '100%' })
            .justifyContent(FlexAlign.Start)
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)

          Button() {
            Text($r('app.string.create_button'))
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themeState.colors.textColorButton)
          }
          .type(ButtonType.Normal)
          .width(184)
          .height(48)
          .borderRadius(8)
          .backgroundColor(this.groupName.trim().length > 0 ?
          this.themeState.colors.buttonColorPrimaryDefault : this.themeState.colors.buttonColorPrimaryDisabled)
          .enabled(this.groupName.trim().length > 0)
          .margin({ top: 16, bottom: 32 })
          .onClick(() => {
            this.handleCreateGroup();
          })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.themeState.colors.bgColorTopBar)
      }
    }
    .width('100%')
    .height('100%')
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

      Text($r('app.string.create_group_chat_title'))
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
  FieldDividerBuilder() {
    Row()
      .width('100%')
      .height(0.5)
      .margin({ left: 16 })
      .backgroundColor(this.themeState.colors.strokeColorSecondary)
  }

  @Builder
  GroupNameInputBuilder() {
    Row() {
      Text($r('app.string.group_name_label'))
        .fontSize(17)
        .fontColor(this.themeState.colors.textColorPrimary)

      TextInput({ placeholder: $r('app.string.group_name_label'), text: this.groupName })
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorPrimary)
        .placeholderColor(this.themeState.colors.textColorTertiary)
        .backgroundColor(Color.Transparent)
        .textAlign(TextAlign.End)
        .border({ width: 0 })
        .padding(0)
        .layoutWeight(1)
        .margin({ left: 16 })
        .onChange((value: string) => {
          this.groupName = value;
        })
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  GroupIDInputBuilder() {
    Row() {
      Text($r('app.string.group_id_field_label'))
        .fontSize(17)
        .fontColor(this.themeState.colors.textColorPrimary)

      TextInput({ placeholder: $r('app.string.group_id_optional_placeholder'), text: this.groupID })
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorPrimary)
        .placeholderColor(this.themeState.colors.textColorTertiary)
        .backgroundColor(Color.Transparent)
        .textAlign(TextAlign.End)
        .border({ width: 0 })
        .padding(0)
        .layoutWeight(1)
        .margin({ left: 16 })
        .onChange((value: string) => {
          this.groupID = value;
        })
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  ParticipantsDisplayBuilder() {
    Column() {
      Text($r('app.string.contact_list_selected_group_member'))
        .fontSize(14)
        .fontColor(this.themeState.colors.textColorSecondary)
        .width('100%')
        .padding({ left: 16, right: 16, top: 24, bottom: 8 })

      Scroll() {
        Row({ space: 20 }) {
          ForEach(this.selectedContacts, (contact: ContactInfo) => {
            this.ParticipantAvatarBuilder(contact)
          }, (contact: ContactInfo) => contact.userID)
        }
        .constraintSize({ minWidth: '100%' })
        .justifyContent(FlexAlign.Start)
        .padding({ left: 16, right: 16, top: 16, bottom: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .backgroundColor(this.themeState.colors.bgColorOperate)
    }
  }

  @Builder
  ParticipantAvatarBuilder(contact: ContactInfo) {
    Column({ space: 6 }) {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: contact.avatarURL,
          name: contact.friendRemark || contact.nickname || contact.userID || '',
        },
        avatarSize: 54 as AvatarSize,
      })

      Text(contact.friendRemark || contact.nickname || contact.userID || '')
        .fontSize(12)
        .fontColor(this.themeState.colors.textColorSecondary)
        .width(54)
        .maxLines(1)
        .textAlign(TextAlign.Center)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(54)
  }

  @Builder
  GroupTypeSelectorBuilder() {
    Row() {
      Text($r('app.string.group_type_label'))
        .fontSize(17)
        .fontColor(this.themeState.colors.textColorPrimary)

      Blank()

      Text(this.groupTypeTitle)
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)

      Image($rawfile('contactlist/contact_arrow.svg'))
        .width(12)
        .height(24)
        .fillColor(this.themeState.colors.textColorTertiary)
        .margin({ left: 4 })
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.showGroupTypeSelector = true;
    })
  }

  @Builder
  GroupPortraitSelectorBuilder() {
    Column() {
      Row() {
        Text($r('app.string.group_portrait'))
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)

        Blank()

        Image(this.portraitOptions[this.selectedPortraitIndex])
          .width(36)
          .height(36)
          .borderRadius(4)
          .objectFit(ImageFit.Cover)
          .backgroundColor(this.themeState.colors.bgColorAvatar)

        Image($rawfile('contactlist/contact_arrow.svg'))
          .width(12)
          .height(24)
          .fillColor(this.themeState.colors.textColorTertiary)
          .margin({ left: 4 })
          .rotate({ angle: this.showPortraitGrid ? 90 : 0 })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.showPortraitGrid = !this.showPortraitGrid;
      })

      if (this.showPortraitGrid) {
        Grid() {
          ForEach(this.portraitOptions, (avatarUrl: string, index: number) => {
            GridItem() {
              this.GroupAvatarItemBuilder(index)
            }
          })
        }
        .columnsTemplate('1fr 1fr 1fr 1fr 1fr')
        .rowsGap(12)
        .columnsGap(12)
        .padding({ left: 12, right: 12, top: 4, bottom: 16 })
        .width('100%')
      }
    }
  }

  @Builder
  GroupAvatarItemBuilder(index: number) {
    Stack() {
      Image(this.portraitOptions[index])
        .width(50)
        .height(50)
        .borderRadius(4)
        .objectFit(ImageFit.Cover)
        .backgroundColor(this.themeState.colors.bgColorAvatar)
        .border({
          width: this.selectedPortraitIndex === index ? 2 : 0,
          color: this.themeState.colors.buttonColorPrimaryDefault,
          radius: 4
        })
    }
    .width(66)
    .height(66)
    .onClick(() => {
      this.selectedPortraitIndex = index;
    })
  }

  private portraitOptions: string[] = (() => {
    const max = 25;
    const limitemax = 10;
    const avatarUrlList: string[] =
      Array.from<undefined, string>({ length: limitemax }, (_: undefined, index: number): string =>
      `https://im.sdk.qcloud.com/download/tuikit-resource/group-avatar/group_avatar_${index + 1}.png`
      );
    return avatarUrlList;
  })();

  private handleCreateGroup() {
    if (this.groupName.trim().length === 0) {
      return;
    }

    const trimmedGroupID = this.groupID.trim();
    if (trimmedGroupID.length > 0) {
      if (this.groupType === GroupType.COMMUNITY) {
        if (!trimmedGroupID.startsWith(GroupCreationComponent.COMMUNITY_GROUP_ID_PREFIX)) {
          Toast.info($r('app.string.community_id_prefix_invalid'), this.getUIContext());
          return;
        }
      } else if (trimmedGroupID.startsWith(GroupCreationComponent.RESERVED_GROUP_ID_PREFIX)) {
        Toast.info($r('app.string.group_id_prefix_invalid'), this.getUIContext());
        return;
      }
    }

    const avatarUrl = this.getGroupAvatarUrl() || '';
    const params = new GroupCreateParams(
      this.groupName,
      this.mapGroupType(this.groupType),
      trimmedGroupID.length > 0 ? trimmedGroupID : undefined,
      avatarUrl,
      this.selectedContacts.map((c: ContactInfo): string => c.userID)
    );

    const self = this;
    const completion = new CreateGroupCompletionHandlerAdapter((createGroupID: string) => {
      if (self.onCreate) {
        const groupInfo: GroupInfo = {
          groupName: self.groupName,
          groupID: createGroupID,
          groupType: self.groupType,
          avatarUrl: avatarUrl,
          selectedPortraitIndex: self.selectedPortraitIndex,
          selectedContacts: self.selectedContacts
        };
        self.onCreate(groupInfo);
      }
    }, (code: number, desc: string) => {
      Toast.error($r('app.string.create_group_failed', code.toString()), self.getUIContext());
      console.error('[GroupCreationComponent] createGroup failed:', code, desc);
    });
    this.groupStore.createGroup(params, completion);
  }

  private mapGroupType(type: GroupType): CoreGroupType {
    switch (type) {
      case GroupType.WORK:
        return CoreGroupType.WORK;
      case GroupType.PUBLIC:
        return CoreGroupType.PUBLIC_GROUP;
      case GroupType.MEETING:
        return CoreGroupType.MEETING;
      case GroupType.AVCHATROOM:
        return CoreGroupType.AV_CHAT_ROOM;
      case GroupType.COMMUNITY:
        return CoreGroupType.COMMUNITY;
      default:
        return CoreGroupType.WORK;
    }
  }

  private getGroupAvatarUrl(): string | undefined {
    if (this.selectedPortraitIndex < 0) {
      return undefined;
    }

    return this.portraitOptions[this.selectedPortraitIndex];
  }
}