import { ThemeState } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index'
import { V2TIMManager, V2TIMFriendInfo, V2TIMGroupMemberInfo, V2TIMGroupMemberInfoResult, V2TIMUserFullInfo } from '@tencentcloud/imsdk'
import { ChatMeetingMessage, ChatMeetingPerson, groupIDOf } from './ChatMeetingMessage'
import { INVITATION_LIMIT, ChatMeetingCoordinator } from './ChatMeetingCoordinator'

const CARD_AVATAR: number = 36

enum ChatMeetingInviteSource {
  GROUP = 0,
  CONTACTS = 1,
}

@Builder
export function ChatMeetingInviteActivity() {
  ChatMeetingInviteView()
}

@Component
struct ChatMeetingInviteView {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance()
  @StorageLink('ChatMeetingInviteMeetingID') private meetingID: string = ''
  @State private source: ChatMeetingInviteSource = ChatMeetingInviteSource.GROUP
  @State private members: ChatMeetingPerson[] = []
  @State private contacts: ChatMeetingPerson[] = []
  @State private selected: ChatMeetingPerson[] = []
  @State private query: string = ''
  @State private searching: boolean = false
  @State private status: string = ''
  @State private loading: boolean = false
  @State private sending: boolean = false
  private excluded: Set<string> = new Set<string>()
  private nextSequence: number = 0
  private visitedSequences: Set<number> = new Set<number>()
  private hasMore: boolean = true
  private contactsLoaded: boolean = false

  aboutToAppear(): void {
    const message = this.message()
    if (message !== undefined) {
      this.excluded = ChatMeetingCoordinator.getExcluded(message)
      this.source = message.hasGroupContext() ? ChatMeetingInviteSource.GROUP : ChatMeetingInviteSource.CONTACTS
      this.load()
    }
  }

  aboutToDisappear(): void {
    ChatMeetingCoordinator.closeInvitePicker()
  }

  private message(): ChatMeetingMessage | undefined {
    return ChatMeetingCoordinator.knownMeetings.get(this.meetingID)
  }

  private visiblePeople(): ChatMeetingPerson[] {
    const source = this.source === ChatMeetingInviteSource.GROUP ? this.members : this.contacts
    const keyword = this.query.trim().toLowerCase()
    if (keyword.length === 0) {
      return source
    }
    return source.filter((person: ChatMeetingPerson): boolean =>
    person.displayName().toLowerCase().includes(keyword))
  }

  private isLocked(person: ChatMeetingPerson): boolean {
    return this.excluded.has(person.id) || person.id === ChatMeetingCoordinator.currentUserID()
  }

  private isSelected(person: ChatMeetingPerson): boolean {
    return this.selected.some((item: ChatMeetingPerson): boolean => item.id === person.id)
  }

  private selectablePeople(): ChatMeetingPerson[] {
    return this.visiblePeople().filter((person: ChatMeetingPerson): boolean => !this.isLocked(person))
  }

  private allSelected(): boolean {
    const selectable = this.selectablePeople()
    return selectable.length > 0 &&
      selectable.every((person: ChatMeetingPerson): boolean => this.isSelected(person))
  }

  private moreAvailable(): boolean {
    return this.source === ChatMeetingInviteSource.GROUP ? this.hasMore : !this.contactsLoaded
  }

  private confirmLabel(): ResourceStr {
    if (this.sending) {
      return `${this.stringOf($r('app.string.demo_meeting_sending'))}(${this.selected.length})`
    }
    return $r('app.string.demo_meeting_confirm_selection_format', this.selected.length)
  }

  private toggle(person: ChatMeetingPerson): void {
    if (this.sending || this.isLocked(person)) {
      return
    }
    const index = this.selected.findIndex((item: ChatMeetingPerson): boolean => item.id === person.id)
    if (index >= 0) {
      this.selected.splice(index, 1)
      return
    }
    if (this.selected.length >= INVITATION_LIMIT) {
      this.status = this.stringWith($r('app.string.demo_meeting_limit_format'), `${INVITATION_LIMIT}`)
      return
    }
    this.selected.push(person)
  }

  private toggleAll(): void {
    if (this.sending) {
      return
    }
    const selectable = this.visiblePeople().filter((person: ChatMeetingPerson): boolean => !this.isLocked(person))
    const allSelected = selectable.every((person: ChatMeetingPerson): boolean => this.isSelected(person))
    if (allSelected) {
      this.selected = this.selected.filter((person: ChatMeetingPerson): boolean =>
      !selectable.some((item: ChatMeetingPerson): boolean => item.id === person.id))
      return
    }
    let overflow = false
    selectable.forEach((person: ChatMeetingPerson) => {
      if (this.isSelected(person)) {
        return
      }
      if (this.selected.length >= INVITATION_LIMIT) {
        overflow = true
        return
      }
      this.selected.push(person)
    })
    if (overflow) {
      this.status = this.stringWith($r('app.string.demo_meeting_limit_format'), `${INVITATION_LIMIT}`)
    }
  }

  private stringWith(resource: Resource, value: string): string {
    try {
      return getContext(this).resourceManager.getStringSync(resource.id).replace(/%[ds]/, value)
    } catch (error) {
      return ''
    }
  }

  private stringOf(resource: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(resource.id)
    } catch (error) {
      return ''
    }
  }

  private load(): void {
    if (this.sending) {
      return
    }
    if (this.source === ChatMeetingInviteSource.GROUP) {
      this.loadMembers()
    } else {
      this.loadContacts()
    }
  }

  private loadMembers(): void {
    const message = this.message()
    if (message === undefined || this.loading || !this.hasMore) {
      return
    }
    const groupID = groupIDOf(message.conversationID)
    if (groupID.length === 0) {
      return
    }
    this.loading = true
    const requested = this.nextSequence
    const generation = ChatMeetingCoordinator.accountGeneration
    V2TIMManager.getGroupManager().getGroupMemberList(groupID, 0, requested)
      .then((result: V2TIMGroupMemberInfoResult): void => {
        if (generation !== ChatMeetingCoordinator.accountGeneration) {
          return
        }
        this.loading = false
        const sequence = result.nextSequence ?? 0
        this.hasMore = sequence !== 0 && sequence !== requested && !this.visitedSequences.has(sequence)
        this.visitedSequences.add(sequence)
        this.nextSequence = sequence
        const merged = this.members.slice()
        const list: V2TIMGroupMemberInfo[] = result.memberInfoList ?? []
        list.forEach((member: V2TIMGroupMemberInfo) => {
          const id = member.userID ?? ''
          if (id.length === 0) {
            return
          }
          const nameCard = member.nameCard ?? ''
          const nickname = member.nickName ?? ''
          const name = nameCard.trim().length > 0 ? nameCard : (nickname.trim().length > 0 ? nickname : id)
          const person = new ChatMeetingPerson(id, name, member.faceURL ?? '')
          const index = merged.findIndex((item: ChatMeetingPerson): boolean => item.id === id)
          if (index >= 0) {
            merged[index] = person
          } else {
            merged.push(person)
          }
        })
        this.members = merged
        this.status = ''
        if (this.source === ChatMeetingInviteSource.GROUP && this.hasMore) {
          this.load()
        }
      })
      .catch((): void => {
        this.loading = false
        if (this.source === ChatMeetingInviteSource.GROUP) {
          this.status = this.stringOf($r('app.string.demo_meeting_query_failed'))
        }
      })
  }

  private loadContacts(): void {
    if (this.contactsLoaded || this.loading) {
      return
    }
    this.loading = true
    const generation = ChatMeetingCoordinator.accountGeneration
    V2TIMManager.getFriendshipManager().getFriendList()
      .then((result: V2TIMFriendInfo[]): void => {
        if (generation !== ChatMeetingCoordinator.accountGeneration) {
          return
        }
        this.loading = false
        this.contactsLoaded = true
        const merged: ChatMeetingPerson[] = []
        result.forEach((friend: V2TIMFriendInfo) => {
          const id = friend.userID ?? ''
          if (id.length === 0) {
            return
          }
          const remark = friend.friendRemark ?? ''
          const name = remark.trim().length > 0 ? remark : id
          merged.push(new ChatMeetingPerson(id, name, ''))
        })
        this.loadFriendProfiles(merged)
        const message = this.message()
        if (message !== undefined && !message.hasGroupContext()) {
          this.selected = this.selected.filter((person: ChatMeetingPerson): boolean =>
          merged.some((item: ChatMeetingPerson): boolean => item.id === person.id))
        }
        this.contacts = merged
        this.status = ''
      })
      .catch((): void => {
        this.loading = false
        if (this.source === ChatMeetingInviteSource.CONTACTS) {
          this.status = this.stringOf($r('app.string.demo_meeting_query_failed'))
        }
      })
  }

  private loadFriendProfiles(people: ChatMeetingPerson[]): void {
    const generation = ChatMeetingCoordinator.accountGeneration
    const meetingID = this.meetingID
    for (let i = 0; i < people.length; i += 100) {
      const batch = people.slice(i, i + 100).map((person: ChatMeetingPerson): string => person.id)
      V2TIMManager.getInstance().getUsersInfo(batch).then((profiles: V2TIMUserFullInfo[]): void => {
        if (generation !== ChatMeetingCoordinator.accountGeneration || this.meetingID !== meetingID) {
          return
        }
        this.contacts = this.contacts.map((person: ChatMeetingPerson): ChatMeetingPerson => {
          const profile = profiles.find((item: V2TIMUserFullInfo): boolean => item.userID === person.id)
          if (profile === undefined) {
            return person
          }
          return new ChatMeetingPerson(person.id, person.name === person.id ? (profile.nickName || person.id) : person.name,
            profile.faceURL ?? '')
        })
      }).catch((): void => {})
    }
  }

  private confirm(): void {
    const message = this.message()
    if (message === undefined || this.sending || this.selected.length === 0) {
      return
    }
    this.sending = true
    this.status = this.stringOf($r('app.string.demo_meeting_sending'))
    const invited = this.selected.map((person: ChatMeetingPerson): string => person.id)
    ChatMeetingCoordinator.invitePeople(message, invited, (failed: Set<string>) => {
      const generation = ChatMeetingCoordinator.accountGeneration
      this.excluded = new Set<string>()
      ChatMeetingCoordinator.getExcluded(message).forEach((id: string) => this.excluded.add(id))
      this.excluded.add(ChatMeetingCoordinator.currentUserID())
      this.selected = this.selected.filter((person: ChatMeetingPerson): boolean => failed.has(person.id))
      this.sending = false
      if (this.selected.length === 0) {
        ChatMeetingCoordinator.closeInvitePicker()
        return
      }
      this.status = this.stringWith($r('app.string.demo_meeting_partial_failure_format'), `${this.selected.length}`)
      if (generation !== ChatMeetingCoordinator.accountGeneration) {
        ChatMeetingCoordinator.closeInvitePicker()
      }
    })
  }

  build() {
    if (this.meetingID.length > 0) {
      Column() {
        Row() {
          Text('✕')
            .fontSize(18)
            .fontColor(this.themeState.colors.textColorPrimary)
            .width(44)
            .height(44)
            .textAlign(TextAlign.Center)
            .onClick(() => ChatMeetingCoordinator.closeInvitePicker())

          Text($r('app.string.demo_meeting_select_participants'))
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeState.colors.textColorPrimary)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)

          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.search_icon'))
              .width(16)
              .height(16)
              .fillColor(this.themeState.colors.textColorPrimary)
          }
          .width(44)
          .height(44)
          .accessibilityText($r('app.string.demo_meeting_search_participants'))
          .onClick(() => {
            this.searching = !this.searching
            if (!this.searching) {
              this.query = ''
            }
          })
        }
        .width('100%')
        .height(44)
        .padding({ left: 4, right: 4 })

        if (this.searching) {
          TextInput({ placeholder: $r('app.string.demo_meeting_search_loaded'), text: this.query })
            .height(36)
            .fontSize(14)
            .margin({ left: 16, right: 16, bottom: 8 })
            .backgroundColor(this.themeState.colors.bgColorInput)
            .onChange((value: string) => {
              this.query = value
            })
        }

        if (this.message()?.hasGroupContext() === true) {
          Row() {
            Column() {
              Text($r('app.string.demo_meeting_group_people'))
                .fontSize(15)
                .fontColor(this.source === ChatMeetingInviteSource.GROUP ? this.themeState.colors.textColorLink :
                  this.themeState.colors.textColorPrimary)
              Column()
                .width(20)
                .height(2)
                .backgroundColor(this.source === ChatMeetingInviteSource.GROUP ?
                  this.themeState.colors.textColorLink : Color.Transparent)
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .onClick(() => {
              this.source = ChatMeetingInviteSource.GROUP
              this.load()
            })

            Column() {
              Text($r('app.string.demo_meeting_other_contacts'))
                .fontSize(15)
                .fontColor(this.source === ChatMeetingInviteSource.CONTACTS ? this.themeState.colors.textColorLink :
                  this.themeState.colors.textColorPrimary)
              Column()
                .width(20)
                .height(2)
                .backgroundColor(this.source === ChatMeetingInviteSource.CONTACTS ?
                  this.themeState.colors.textColorLink : Color.Transparent)
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .onClick(() => {
              this.source = ChatMeetingInviteSource.CONTACTS
              this.load()
            })
          }
          .width('100%')
          .height(40)
        }

        Row({ space: 8 }) {
          Checkbox()
            .width(24)
            .height(24)
            .select(this.allSelected())
            .selectedColor(this.themeState.colors.textColorLink)
            .enabled(!this.sending && this.selectablePeople().length > 0)
            .onClick(() => this.toggleAll())

          Text(this.message()?.hasGroupContext() === true && this.hasMore
            ? $r('app.string.demo_meeting_select_all_loaded_format', this.visiblePeople().length)
            : $r('app.string.demo_meeting_select_all_format', this.visiblePeople().length))
            .fontSize(18)
            .fontColor(this.selectablePeople().length > 0 && !this.sending ?
              this.themeState.colors.textColorLink : this.themeState.colors.textColorDisable)
            .layoutWeight(1)
            .maxLines(1)
        }
        .width('100%')
        .height(56)
        .padding({ left: 16, right: 16 })
        .onClick(() => this.toggleAll())

        Divider().color(this.themeState.colors.strokeColorPrimary).strokeWidth(0.5)

        List({ space: 0 }) {
          ForEach(this.visiblePeople(), (person: ChatMeetingPerson) => {
            ListItem() {
              Row({ space: 12 }) {
                Stack({ alignContent: Alignment.Center }) {
                  Column()
                    .width(CARD_AVATAR)
                    .height(CARD_AVATAR)
                    .borderRadius(4)
                    .backgroundColor(this.themeState.colors.tagColorLevel1)

                  if (person.avatar.length > 0) {
                    Image(person.avatar).width(CARD_AVATAR).height(CARD_AVATAR).borderRadius(4).objectFit(ImageFit.Cover)
                  } else {
                    Text(person.displayName().substring(0, 1)).fontSize(14).fontColor(Color.White)
                  }
                }
                .width(CARD_AVATAR)
                .height(CARD_AVATAR)

                Text(person.displayName())
                  .fontSize(15)
                  .fontColor(this.isLocked(person) ? this.themeState.colors.textColorDisable :
                    this.themeState.colors.textColorPrimary)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })

                Checkbox({ name: person.id })
                  .select(this.isSelected(person))
                  .selectedColor(this.themeState.colors.textColorLink)
                  .enabled(!this.isLocked(person) && !this.sending)
                  .onClick(() => this.toggle(person))
              }
              .width('100%')
              .height(56)
              .padding({ left: 16, right: 16 })
            }
          }, (person: ChatMeetingPerson) => person.id)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .visibility(this.visiblePeople().length === 0 ? Visibility.None : Visibility.Visible)
        .onReachEnd(() => this.load())

        if (this.visiblePeople().length === 0) {
          Column() {
            Text(this.loading ? $r('app.string.demo_meeting_checking') :
              $r('app.string.demo_meeting_empty_participants'))
              .fontSize(15)
              .fontColor(this.themeState.colors.textColorSecondary)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.moreAvailable()) {
          Text(this.loading ? $r('app.string.demo_meeting_checking') : $r('app.string.demo_meeting_load_more'))
            .fontSize(13)
            .fontColor(this.loading || this.sending ?
              this.themeState.colors.textColorDisable : this.themeState.colors.textColorLink)
            .width('100%')
            .height(40)
            .textAlign(TextAlign.Center)
            .onClick(() => this.load())
        }

        if (this.status.length > 0) {
          Text(this.status)
            .fontSize(13)
            .fontColor(this.themeState.colors.textColorSecondary)
            .width('100%')
            .padding({ left: 16, right: 16, top: 6, bottom: 6 })
        }

        Row() {
          Text(this.confirmLabel())
            .fontSize(16)
            .fontColor(Color.White)
            .width('100%')
            .height(44)
            .textAlign(TextAlign.Center)
            .borderRadius(8)
            .backgroundColor(this.selected.length === 0 || this.sending ?
              this.themeState.colors.buttonColorPrimaryDisabled : this.themeState.colors.buttonColorPrimaryDefault)
            .onClick(() => this.confirm())
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 16 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.themeState.colors.bgColorOperate)
    }
  }
}
