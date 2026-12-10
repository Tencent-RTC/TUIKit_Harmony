import { ContactState, ContactStore, FriendApplicationInfo } from '@tencentcloud/atomicxcore';
import {
  AtomicxNavigator,
  Avatar,
  AvatarContentType,
  AvatarSize,
  BackButton,
  FilterSearchBar,
  PageNavBar,
  TextUtils,
  ThemeState
} from '../../../basecomponent/Index';
import { CompletionHandlerAdapter } from '../../../basecomponent/utils/CompletionHandlers';
import { ImmersiveMode, LevelMode } from '@ohos.promptAction';

interface FriendRequestInfoArgs {
  application: FriendApplicationInfo;
  contactStore: ContactStore;
  onProcessed?: () => void;
}

@Builder
function FriendRequestInfoPageBuilder(args: Object) {
  FriendRequestInfoDialog({
    application: (args as FriendRequestInfoArgs).application,
    contactStore: (args as FriendRequestInfoArgs).contactStore,
    onClose: () => {
      AtomicxNavigator.pop();
    },
    onProcessed: (args as FriendRequestInfoArgs).onProcessed
  })
}

@Component
struct FriendRequestInfoDialog {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @Prop application: FriendApplicationInfo;
  @Prop contactStore: ContactStore;
  onClose?: () => void;
  onProcessed?: () => void;
  @State private isProcessing: boolean = false;

  build() {
    Column() {

      Stack({ alignContent: Alignment.Center }) {

        Text($r('app.string.friend_request_info'))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themeState.colors.textColorPrimary)
          .textAlign(TextAlign.Center)

        Row() {
          BackButton({
            onBack: () => {
            this.handleClose();
          }
          })
        }
        .width('100%')
        .justifyContent(FlexAlign.Start)
      }
      .width('100%')
      .height(56)

      // Divider
      Divider()
        .height(0.5)
        .color(this.themeState.colors.strokeColorSecondary) // Figma: #E0E0E0


      Row() {
        // Avatar
        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: this.application.avatarURL,
            name: TextUtils.getAvatarLetter(this.application.title || this.application.userID || ''),
          },
          avatarSize: AvatarSize.L
        })
        // User info
        Column() {
          Text(this.application.title || this.application.userID || '')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.themeState.colors.textColorPrimary)// Figma: rgba(0, 0, 0, 0.9)
            .textAlign(TextAlign.Start)
            .width('100%')

          Text(`ID：${this.application.userID || ''}`)
            .fontSize(12)
            .fontColor(this.themeState.colors.textColorSecondary)// Figma: rgba(0, 0, 0, 0.55)
            .textAlign(TextAlign.Start)
            .width('100%')
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Start)
        .layoutWeight(1)
        .margin({ left: 18 })
      }
      .width('100%')
      .padding({
        left: 16,
        right: 16,
        top: 10,
        bottom: 10
      })
      .alignItems(VerticalAlign.Center)


      if (this.application.addWording) {
        Column() {
          // Title
          Row() {
            Text($r('app.string.validation_message'))
              .fontSize(16)
              .fontColor(this.themeState.colors.textColorSecondary) // Figma: rgba(0, 0, 0, 0.55)
            Blank().width(35);

            Text(this.application.addWording)
              .fontSize(16)
              .fontColor(this.themeState.colors.textColorPrimary)// Figma: rgba(0, 0, 0, 0.9)
              .textAlign(TextAlign.Center)
          }
        }
        .width('100%')
        .padding({
          left: 16,
          right: 16,
          top: 12,
          bottom: 12
        })
        .alignItems(HorizontalAlign.Start)
      }

      Row() {
        // Agree button
        Button($r('app.string.agree_button'))
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorButton)// Figma: #FFFFFF
          .backgroundColor(this.themeState.colors.textColorLink)// Figma: #147AFF
          .borderRadius(10)
          .width(160)
          .height(44)
          .enabled(!this.isProcessing)
          .onClick(() => this.handleFriendApplication(true))

        // Refuse button
        Button($r('app.string.refuse_button'))
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorError)// Figma: #FF584C
          .backgroundColor(this.themeState.colors.bgColorInput)// Figma: rgba(249, 249, 249, 0.94)
          .borderRadius(10)
          .width(160)
          .height(44)
          .enabled(!this.isProcessing)
          .onClick(() => this.handleFriendApplication(false))
          .margin({ left: 20 })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .padding({
        left: 16,
        right: 16,
        top: 40,
        bottom: 34
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate) // Figma: #FFFFFF
  }

  private handleClose() {
    if (this.onClose) {
      this.onClose();
    }

    // this.controller.close();
  }

  private handleFriendApplication(accept: boolean) {
    if (this.isProcessing) {
      return;
    }

    this.isProcessing = true;

    const completion = new CompletionHandlerAdapter(() => {
      this.isProcessing = false;
      if (this.onProcessed) {
        this.onProcessed();
      }
      this.handleClose();
    }, (code: number, desc: string) => {
      this.isProcessing = false;
      console.error('Failed to process friend application:', code, desc);
      if (this.onProcessed) {
        this.onProcessed();
      }
      this.handleClose();
    });

    if (accept) {
      this.contactStore.acceptFriendApplication(this.application, completion);
    } else {
      this.contactStore.refuseFriendApplication(this.application, completion);
    }
  }
}

@Component
export struct FriendApplicationListView {
  // Callback function
  onBack?: () => void;
  // Theme management
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  // Reuse external store - must be observable
  @ObjectLink contactStore: ContactStore;
  @State private contactState: ContactState = this.contactStore.state as ContactState;
  @State private isLoading: boolean = true;
  @State private searchKeyword: string = '';
  private friendRequestInfoDialogController: CustomDialogController | null = null;
  @State private dialogAnimationOffset: number = 100;

  aboutToAppear() {
    console.info('NewContactsPage aboutToAppear');
    this.contactState = this.contactStore.state as ContactState;
    this.loadFriendApplications();
    this.contactStore.clearFriendApplicationUnreadCount();
  }

  aboutToDisappear() {
    console.info('NewContactsPage aboutToDisappear');
  }

  onBackPress(): boolean | void {
    console.info('NewContactsPage onBackPress');
    this.handleBack();
    return true;
  }

  build() {
    Column() {
      PageNavBar({
        title: $r('app.string.new_contacts_title'),
        onBack: () => {
          this.handleBack();
        }
      })

      FilterSearchBar({ text: $searchKeyword })

      if (this.isLoading) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
          Text($r('app.string.loading_applications'))
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorSecondary)
            .margin({ top: 10 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.themeState.colors.bgColorOperate)
      } else if (this.contactState.friendApplicationList.length === 0) {
        Column() {
          Text($r('app.string.no_friend_applications_title'))
            .fontSize(16)
            .fontColor(this.themeState.colors.textColorSecondary)
            .fontWeight(FontWeight.Medium)
            .margin({ bottom: 8 })

          Text($r('app.string.no_friend_applications_desc'))
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorTertiary)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 32, right: 32 })
        .backgroundColor(this.themeState.colors.bgColorOperate)
      } else {
        Column() {
          List() {
            ForEach(this.filteredApplications(), (application: FriendApplicationInfo) => {
              ListItem() {
                this.ApplicationRowBuilder(application)
              }
            }, (application: FriendApplicationInfo) => `${application.userID}_${application.type}`)
          }
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        .width('100%')
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .backgroundColor(this.themeState.colors.bgColorTopBar)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorTopBar)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  private filteredApplications(): FriendApplicationInfo[] {
    const keyword = this.searchKeyword.trim().toLowerCase();
    if (!keyword) {
      return this.contactState.friendApplicationList;
    }
    return this.contactState.friendApplicationList.filter((application: FriendApplicationInfo): boolean =>
    (application.title ?? '').toLowerCase().includes(keyword) ||
      application.userID.toLowerCase().includes(keyword));
  }

  @Builder
  ApplicationRowBuilder(application: FriendApplicationInfo) {
    Column() {
      Row() {
        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: application.avatarURL,
            name: application.title || application.userID || '',
          },
          avatarSize: AvatarSize.L
        })

        Column() {
          Text(application.title || application.userID || '')
            .fontSize(17)
            .fontColor(this.themeState.colors.textColorPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          if (application.addWording || application.source) {
            Text(application.addWording || application.source)
              .fontSize(14)
              .fontColor(this.themeState.colors.textColorSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 2 })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ left: 12, right: 8 })
        .onClick(() => this.navigateToFriendRequestInfo(application))

        Text($r('app.string.refuse_button'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeState.colors.textColorPrimary)
          .textAlign(TextAlign.Center)
          .width(52)
          .height(30)
          .borderRadius(4)
          .backgroundColor(this.themeState.colors.buttonColorSecondaryDefault)
          .onClick(() => this.handleFriendApplication(application, false))

        Text($r('app.string.agree_button'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeState.colors.textColorButton)
          .textAlign(TextAlign.Center)
          .width(52)
          .height(30)
          .borderRadius(4)
          .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)
          .margin({ left: 8 })
          .onClick(() => this.handleFriendApplication(application, true))
      }
      .width('100%')
      .height(72)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Divider()
        .strokeWidth(0.5)
        .color(this.themeState.colors.strokeColorSecondary)
        .margin({ left: 76 })
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  // no helper needed; directly observe first-level unread count on state

  @Builder
  FriendRequestInfoDialogBuilder(application: FriendApplicationInfo): void {
    Column() {
      FriendRequestInfoDialog({
        application: application,
        contactStore: this.contactStore,
        onClose: () => {
          console.info('Friend request info dialog closed');

          if (this.friendRequestInfoDialogController) {
            const controller = this.friendRequestInfoDialogController;
            this.friendRequestInfoDialogController = null;
            controller.close();
          }
        },
        onProcessed: () => {
          console.info('Friend request processed, reloading list');

          // this.loadFriendApplications();
        }
      })
    }
    .width('100%')
    .height('100%')
    .translate({ x: `${this.dialogAnimationOffset}%` })
    .onAppear(() => {

      animateTo({
        duration: 300,
        curve: Curve.EaseInOut
      }, () => {
        this.dialogAnimationOffset = 0;
      });
    })
  }

  private handleBack() {
    if (this.onBack) {

      this.onBack();
    } else {

      this.getUIContext().getRouter().back();
    }
  }

  private loadFriendApplications() {
    this.isLoading = true;
    this.contactStore.loadFriendApplications(new CompletionHandlerAdapter(() => {
      this.isLoading = false;
    }, (code: number, desc: string) => {
      console.error('Failed to load friend applications:', code, desc);
      this.isLoading = false;
    }));
  }

  private handleFriendApplication(application: FriendApplicationInfo, accept: boolean) {
    const completion = new CompletionHandlerAdapter(undefined, (code: number, desc: string) => {
      console.error('Failed to process friend application:', code, desc);
    });
    if (accept) {
      this.contactStore.acceptFriendApplication(application, completion);
    } else {
      this.contactStore.refuseFriendApplication(application, completion);
    }
  }

  private navigateToFriendRequestInfo(application: FriendApplicationInfo) {
    console.info('Show friend request info dialog');
    const pageArgs: FriendRequestInfoArgs = {
      application: application,
      contactStore: this.contactStore
    };
    if (AtomicxNavigator.push(wrapBuilder(FriendRequestInfoPageBuilder), pageArgs)) {
      return;
    }


    if (this.friendRequestInfoDialogController) {
      this.friendRequestInfoDialogController.close();
      this.friendRequestInfoDialogController = null;
    }


    this.dialogAnimationOffset = 100;


    this.friendRequestInfoDialogController = new CustomDialogController({
      builder: () => this.FriendRequestInfoDialogBuilder(application),
      autoCancel: false,
      alignment: DialogAlignment.Center,
      customStyle: true,
      keyboardAvoidMode: KeyboardAvoidMode.NONE,
      maskColor: 'rgba(0, 0, 0, 0)',
      cancel: () => {
        this.friendRequestInfoDialogController = null;
      },
      levelMode: LevelMode.EMBEDDED,
      immersiveMode: ImmersiveMode.EXTEND,
      openAnimation: {
        duration: 300,
        curve: Curve.EaseInOut,
        playMode: PlayMode.Normal,
        onFinish: () => {

        }
      },
      closeAnimation: {
        duration: 250,
        curve: Curve.EaseInOut,
        playMode: PlayMode.Normal,
        onFinish: () => {

        }
      }
    });


    this.friendRequestInfoDialogController.open();
  }
}