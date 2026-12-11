import { inputMethod } from '@kit.IMEKit'
import {
  LoginStore, RoomInfo, RoomListener, RoomStatus, RoomStore, RoomUser,
  ScheduleRoomOptions, ScheduleRoomOptionsModifyFlag,
} from '@tencentcloud/atomicxcore'
import { RoomAvatar } from '../../base/avatar/RoomAvatar'
import { RoomToast } from '../../base/toast/RoomToast'
import { RoomNavigationBar } from '../../base/theme/RoomNavigationBar'
import { RoomResources } from '../../base/util/RoomResources'
import { RoomWheelPicker } from '../../base/theme/RoomWheelPicker'
import { RoomUserPicker } from '../../inroom/features/userpicker/RoomUserPicker'
import { RoomScheduleUtil } from './RoomScheduleUtil'

class RoomScheduleController {
  roomID: string = ''
  isEditMode: boolean = false
  roomName: string = ''
  startTime: number = RoomScheduleUtil.defaultStartTime()
  durationMinutes: number = 60
  timeZoneValue: string = RoomScheduleUtil.currentTimeZoneValue()
  attendees: RoomUser[] = []
  editingRoomInfo?: RoomInfo
  isSubmitting: boolean = false
  isLoadingAttendees: boolean = false
  onChanged?: () => void
  onCreated?: (roomID: string) => void
  onUpdated?: (changed: boolean) => void
  onError?: (message: string) => void
  private originalAttendeeIDs: Set<string> = new Set<string>()
  private loadingRoomInfo: boolean = false
  private generation: number = 0

  reset(): void {
    this.roomName = this.defaultRoomName()
    this.startTime = RoomScheduleUtil.defaultStartTime()
    this.durationMinutes = 60
    this.timeZoneValue = RoomScheduleUtil.currentTimeZoneValue()
    this.attendees = []
    this.originalAttendeeIDs.clear()
    this.onChanged?.()
  }

  detach(): void { this.generation++ }

  load(): void {
    if (!this.isEditMode || this.editingRoomInfo !== undefined || this.loadingRoomInfo) { return }
    this.loadingRoomInfo = true
    const request = ++this.generation
    RoomStore.shared().getRoomInfo(this.roomID).then((info: RoomInfo) => {
      if (request !== this.generation) { return }
      this.loadingRoomInfo = false
      this.editingRoomInfo = info
      this.roomName = info.roomName
      this.startTime = info.scheduledStartTime * 1000
      this.durationMinutes = Math.max(0, info.scheduledEndTime - info.scheduledStartTime) / 60
      this.timeZoneValue = RoomScheduleUtil.currentTimeZoneValue(this.startTime)
      this.attendees = info.scheduleAttendees.filter((user: RoomUser) => user.userID !== this.localUserID())
      this.originalAttendeeIDs = new Set(info.scheduleAttendees.map((user: RoomUser) => user.userID))
      this.isLoadingAttendees = true
      this.onChanged?.()
      this.loadAttendees(request)
    }).catch((error: Error) => {
      if (request !== this.generation) { return }
      this.loadingRoomInfo = false
      this.onError?.(error.message)
    })
  }

  private loadAttendees(request: number): void {
    const allAttendees: RoomUser[] = []
    const cursors = new Set<string>()
    const loadPage = (cursor: string | undefined): void => {
      RoomStore.shared().getScheduledAttendees(this.roomID, cursor).then((result) => {
        if (request !== this.generation) { return }
        allAttendees.push(...result.data)
        if (result.cursor.length > 0 && !cursors.has(result.cursor)) {
          cursors.add(result.cursor)
          loadPage(result.cursor)
          return
        }
        this.attendees = allAttendees.filter((user: RoomUser) => user.userID !== this.localUserID())
        this.originalAttendeeIDs = new Set(allAttendees.map((user: RoomUser) => user.userID))
        this.isLoadingAttendees = false
        this.onChanged?.()
      }).catch((error: Error) => {
        if (request !== this.generation) { return }
        this.isLoadingAttendees = false
        this.onChanged?.()
        this.onError?.(error.message)
      })
    }
    loadPage(undefined)
  }

  async submit(passwordEnabled: boolean, password: string, microphoneOff: boolean, cameraOff: boolean): Promise<void> {
    if (this.isSubmitting || this.isLoadingAttendees) { return }
    const original: RoomInfo | undefined = this.isEditMode ? this.editingRoomInfo : undefined
    if (this.isEditMode && (original === undefined || original.roomStatus === RoomStatus.running)) { return }
    const trimmedName = this.roomName.trim()
    this.roomName = trimmedName.length > 0 ? trimmedName : this.defaultRoomName()
    if (this.roomName.length === 0 || this.roomName.length > 15) {
      this.onError?.(RoomResources.string('roomkit_schedule_error_topic').replace('%1$s', '1').replace('%2$s', '15'))
      return
    }
    const normalizedPassword = passwordEnabled ? password.trim() : ''
    if (!this.isEditMode && passwordEnabled && !/^\d{6}$/.test(normalizedPassword)) {
      this.onError?.(RoomResources.string('roomkit_schedule_password_hint'))
      return
    }
    if (this.startTime <= Date.now()) {
      this.onError?.(RoomResources.string('roomkit_schedule_start_before_now'))
      return
    }
    this.isSubmitting = true
    const request = this.generation
    this.onChanged?.()
    const options = new ScheduleRoomOptions(this.roomName, normalizedPassword, Math.floor(this.startTime / 1000),
      Math.floor(this.startTime / 1000) + this.durationMinutes * 60, 300,
      this.attendees.map((user: RoomUser) => user.userID), microphoneOff, cameraOff)
    try {
      if (original === undefined) {
        const createdRoomID = Math.floor(Math.random() * 900000 + 100000).toString()
        await RoomStore.shared().scheduleRoom(createdRoomID, options)
        if (request === this.generation) { this.onCreated?.(createdRoomID) }
      } else {
        const changed = await this.update(options, original, request)
        if (request === this.generation) { this.onUpdated?.(changed) }
      }
    } catch (error) {
      if (request === this.generation) { this.onError?.((error as Error).message) }
    } finally {
      if (request === this.generation) {
        this.isSubmitting = false
        this.onChanged?.()
      }
    }
  }

  private async update(options: ScheduleRoomOptions, original: RoomInfo, request: number): Promise<boolean> {
    const flags: ScheduleRoomOptionsModifyFlag[] = []
    if (options.roomName !== original.roomName) { flags.push(ScheduleRoomOptionsModifyFlag.roomName) }
    if (options.scheduleStartTime !== original.scheduledStartTime) { flags.push(ScheduleRoomOptionsModifyFlag.scheduleStartTime) }
    if (options.scheduleEndTime !== original.scheduledEndTime) { flags.push(ScheduleRoomOptionsModifyFlag.scheduleEndTime) }
    const updatedIDs = new Set(this.attendees.map((user: RoomUser) => user.userID))
    const toAdd = Array.from(updatedIDs).filter((id: string) => !this.originalAttendeeIDs.has(id))
    const toRemove = Array.from(this.originalAttendeeIDs).filter((id: string) => !updatedIDs.has(id) && id !== this.localUserID())
    if (flags.length === 0 && toAdd.length === 0 && toRemove.length === 0) { return false }
    if (flags.length > 0) { await RoomStore.shared().updateScheduledRoom(this.roomID, options, flags) }
    if (request !== this.generation) { return false }
    if (toAdd.length > 0) { await RoomStore.shared().addScheduledAttendees(this.roomID, toAdd) }
    if (request !== this.generation) { return false }
    if (toRemove.length > 0) { await RoomStore.shared().removeScheduledAttendees(this.roomID, toRemove) }
    return request === this.generation
  }

  defaultRoomName(): string {
    const profile = LoginStore.shared().state.loginUserInfo
    const name = (profile?.nickname ?? '').length > 0 ? profile?.nickname ?? '' : profile?.userID ?? ''
    const roomName = RoomResources.string('roomkit_schedule_default_topic').replace('%1$s', name)
    return Array.from(roomName).slice(0, 15).join('')
  }

  localUserID(): string { return LoginStore.shared().state.loginUserInfo?.userID ?? '' }

  localUser(): RoomUser {
    const profile = LoginStore.shared().state.loginUserInfo
    const name = (profile?.nickname ?? '').length > 0 ? profile?.nickname ?? '' : profile?.userID ?? ''
    return new RoomUser(profile?.userID ?? '', name, profile?.avatarURL ?? '')
  }

  publish(): void { this.onChanged?.() }
}

@Component
export struct RoomSchedulePage {
  @Prop @Watch('onActiveChanged') active: boolean = true
  @Prop roomID: string = ''
  @Prop isEditMode: boolean = false
  @Prop isShowDetailPage: boolean = true
  onBack: () => void = () => {}
  onCreated: (roomID: string) => void = () => {}
  onUpdated: () => void = () => {}
  onRemoved: () => void = () => {}
  @State private roomName: string = ''
  @State private startTime: number = RoomScheduleUtil.defaultStartTime()
  @State private durationMinutes: number = 60
  @State private timeZoneValue: string = RoomScheduleUtil.currentTimeZoneValue()
  @State private attendees: RoomUser[] = []
  @State private isLoadingAttendees: boolean = false
  @State private isSubmitting: boolean = false
  @State private passwordEnabled: boolean = false
  @State private password: string = ''
  @State private microphoneOff: boolean = false
  @State private cameraOff: boolean = false
  @State private pickerVisible: boolean = false
  @State private pickerKind: string = ''
  @State private pickerColumns: string[][] = []
  @State private pickerSelected: number[] = []
  @State private pickerFlex: number[] = []
  @State private userPickerVisible: boolean = false
  @StorageProp('tuilivekit.safeArea.bottom') private safeBottom: number = 0
  private controller: RoomScheduleController = new RoomScheduleController()
  private listener: RoomListener = new RoomListener()

  aboutToAppear(): void {
    this.controller.roomID = this.roomID
    this.controller.isEditMode = this.isEditMode
    this.controller.onChanged = () => this.sync()
    this.controller.onCreated = (roomID: string) => {
      this.onCreated(roomID)
      if (!this.isShowDetailPage) { this.onBack() }
    }
    this.controller.onUpdated = (changed: boolean) => {
      if (changed) { RoomToast.show(RoomResources.string('roomkit_pre_room_edit_meeting_success')) }
      this.onUpdated()
    }
    this.controller.onError = (message: string) => RoomToast.show(message)
    this.listener.onScheduledRoomCancelled = (info: RoomInfo) => {
      if (info.roomID === this.roomID) { RoomToast.show(RoomResources.string('roomkit_schedule_meeting_cancelled')); this.onRemoved() }
    }
    this.listener.onRemovedFromScheduledRoom = (info: RoomInfo) => {
      if (info.roomID === this.roomID) { RoomToast.show(RoomResources.string('roomkit_schedule_meeting_cancelled')); this.onRemoved() }
    }
    RoomStore.shared().addRoomListener(this.listener)
    if (!this.isEditMode) { this.controller.reset() } else if (this.active) { this.controller.load() }
  }

  aboutToDisappear(): void {
    this.controller.detach()
    RoomStore.shared().removeRoomListener(this.listener)
  }

  private onActiveChanged(): void { if (this.active) { this.controller.load() } }

  private sync(): void {
    this.roomName = this.controller.roomName
    this.startTime = this.controller.startTime
    this.durationMinutes = this.controller.durationMinutes
    this.timeZoneValue = this.controller.timeZoneValue
    this.attendees = this.controller.attendees
    this.isLoadingAttendees = this.controller.isLoadingAttendees
    this.isSubmitting = this.controller.isSubmitting
  }

  @Builder
  private titleLabel(title: string) {
    Text(title).width(88).fontSize(15).fontColor($r('app.color.roomkit_fg_primary'))
  }

  @Builder
  private valueRow(title: string, valueProvider: () => string, action: () => void) {
    Row() {
      this.titleLabel(title)
      Text(valueProvider()).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.End)
        .fontSize(15).fontColor($r('app.color.roomkit_fg_secondary')).margin({ left: 16 })
      Image($r('app.media.roomkit_icon_chevron_right_tertiary')).width(16).height(16).margin({ left: 4 })
    }
    .width('100%').height(56).onClick(action)
  }

  @Builder
  private switchRow(title: string, isOnProvider: () => boolean, action: (value: boolean) => void) {
    Row() {
      Text(title).layoutWeight(1).fontSize(15).fontColor($r('app.color.roomkit_fg_primary'))
      Toggle({ type: ToggleType.Switch, isOn: isOnProvider() }).width(40).height(22)
        .selectedColor($r('app.color.roomkit_accent')).onChange(action)
    }
    .width('100%').height(56)
  }

  @Builder
  private membersRow() {
    Row() {
      this.titleLabel(RoomResources.string('roomkit_common_participants'))
      if (this.attendees.length === 0) {
        Text(RoomResources.string('roomkit_pre_room_add_member')).layoutWeight(1).textAlign(TextAlign.End)
          .fontSize(15).fontColor($r('app.color.roomkit_fg_tertiary')).margin({ left: 16 })
      } else {
        Row() {
          ForEach(([this.controller.localUser()] as RoomUser[]).concat(this.attendees).slice(0, 3), (user: RoomUser, index: number) => {
            RoomAvatar({ text: user.userName, url: user.avatarURL, avatarSize: 24 }).margin({ left: index === 0 ? 0 : -6 })
          }, (user: RoomUser) => user.userID)
          Text(RoomResources.string(this.attendees.length + 1 > 3 ? 'roomkit_schedule_members_more' : 'roomkit_schedule_members_count')
            .replace('%1$s', (this.attendees.length + 1).toString()))
            .fontSize(15).fontColor($r('app.color.roomkit_fg_secondary')).margin({ left: 4 })
        }
        .layoutWeight(1).justifyContent(FlexAlign.End).margin({ left: 16 })
      }
      Image($r('app.media.roomkit_icon_chevron_right_tertiary')).width(16).height(16).margin({ left: 4 })
    }
    .width('100%').height(56).enabled(!this.isLoadingAttendees).onClick(() => this.openUserPicker())
  }

  private closeKeyboard(): void {
    this.getUIContext().getFocusController().clearFocus()
    inputMethod.getController().stopInputSession()
  }

  private openUserPicker(): void {
    this.closeKeyboard()
    this.userPickerVisible = true
  }

  private openStartPicker(): void {
    this.closeKeyboard()
    const currentDate = RoomScheduleUtil.dateValue(this.startTime, this.timeZoneValue)
    const dates = RoomScheduleUtil.dateOptions(this.timeZoneValue)
    if (!dates.includes(currentDate)) { dates.push(currentDate); dates.sort() }
    const hours: string[] = []
    const minutes: string[] = []
    for (let hour = 0; hour < 24; hour++) { hours.push(RoomScheduleUtil.pad(hour) + RoomResources.string('roomkit_schedule_hour_unit')) }
    for (let minute = 0; minute < 60; minute += 5) { minutes.push(RoomScheduleUtil.pad(minute) + RoomResources.string('roomkit_schedule_minute_unit')) }
    this.pickerKind = 'start'
    this.pickerColumns = [dates.map((value: string) => RoomScheduleUtil.formatPickerDate(value, this.timeZoneValue)), hours, minutes]
    this.pickerSelected = [dates.indexOf(currentDate), RoomScheduleUtil.hour(this.startTime, this.timeZoneValue),
      Math.floor(RoomScheduleUtil.minute(this.startTime, this.timeZoneValue) / 5)]
    this.pickerFlex = [1.45, 0.7, 0.7]
    this.pickerVisible = true
  }

  private openDurationPicker(): void {
    this.closeKeyboard()
    const options = [...RoomScheduleUtil.durations]
    if (!options.includes(this.durationMinutes)) { options.push(this.durationMinutes); options.sort((a: number, b: number) => a - b) }
    this.pickerKind = 'duration'
    this.pickerColumns = [options.map((value: number) => RoomScheduleUtil.formatDuration(value))]
    this.pickerSelected = [options.indexOf(this.durationMinutes)]
    this.pickerFlex = [1]
    this.pickerVisible = true
  }

  private openTimeZonePicker(): void {
    this.closeKeyboard()
    const values = [...RoomScheduleUtil.timeZones]
    if (!values.includes(this.timeZoneValue)) { values.push(this.timeZoneValue) }
    this.pickerKind = 'timezone'
    this.pickerColumns = [values.map((value: string) => RoomScheduleUtil.formatTimeZone(value))]
    this.pickerSelected = [values.indexOf(this.timeZoneValue)]
    this.pickerFlex = [1]
    this.pickerVisible = true
  }

  private handlePicker(indexes: number[]): void {
    if (this.pickerKind === 'start') {
      const dates = RoomScheduleUtil.dateOptions(this.timeZoneValue)
      const currentDate = RoomScheduleUtil.dateValue(this.startTime, this.timeZoneValue)
      if (!dates.includes(currentDate)) { dates.push(currentDate); dates.sort() }
      const picked = RoomScheduleUtil.timestamp(dates[indexes[0]], indexes[1], indexes[2] * 5, this.timeZoneValue)
      if (picked <= Date.now()) { RoomToast.show(RoomResources.string('roomkit_schedule_start_before_now')); return }
      this.controller.startTime = picked
    } else if (this.pickerKind === 'duration') {
      const options = [...RoomScheduleUtil.durations]
      if (!options.includes(this.durationMinutes)) { options.push(this.durationMinutes); options.sort((a: number, b: number) => a - b) }
      this.controller.durationMinutes = options[indexes[0]]
    } else if (this.pickerKind === 'timezone') {
      const values = [...RoomScheduleUtil.timeZones]
      if (!values.includes(this.timeZoneValue)) { values.push(this.timeZoneValue) }
      const date = RoomScheduleUtil.dateValue(this.startTime, this.timeZoneValue)
      const hour = RoomScheduleUtil.hour(this.startTime, this.timeZoneValue)
      const minute = RoomScheduleUtil.minute(this.startTime, this.timeZoneValue)
      this.controller.timeZoneValue = values[indexes[0]]
      this.controller.startTime = RoomScheduleUtil.timestamp(date, hour, minute, this.controller.timeZoneValue)
    }
    this.controller.publish()
  }

  private togglePassword(value: boolean): void {
    this.passwordEnabled = value
    if (!value) { this.password = '' } else if (this.password.length === 0) {
      this.password = Math.floor(Math.random() * 900000 + 100000).toString()
    }
  }

  private handleBack(): void {
    if (!this.isSubmitting) { this.onBack() }
  }

  build() {
    Stack() {
      Column() {
        RoomNavigationBar({ title: RoomResources.string(this.isEditMode ? 'roomkit_pre_room_edit_meeting_info' : 'roomkit_schedule_title'),
          onBack: () => this.handleBack() })

        Scroll() {
          Column({ space: 12 }) {
            Column() {
              Row({ space: 16 }) {
                this.titleLabel(RoomResources.string('roomkit_pre_room_meeting_name'))
                TextInput({ text: this.roomName, placeholder: RoomResources.string('roomkit_schedule_topic_placeholder') })
                  .layoutWeight(1).height(32).padding(0).backgroundColor(Color.Transparent).textAlign(TextAlign.End)
                  .fontSize(15).fontColor($r('app.color.roomkit_fg_secondary')).placeholderColor($r('app.color.roomkit_fg_tertiary')).maxLength(15)
                  .onChange((value: string) => { this.roomName = value; this.controller.roomName = value })
              }
              .width('100%').height(56)
              this.valueRow(RoomResources.string('roomkit_schedule_start_time'), () => RoomScheduleUtil.formatDateTime(this.startTime, this.timeZoneValue),
                () => this.openStartPicker())
              this.valueRow(RoomResources.string('roomkit_schedule_duration'), () => RoomScheduleUtil.formatDuration(this.durationMinutes),
                () => this.openDurationPicker())
              this.valueRow(RoomResources.string('roomkit_schedule_timezone'), () => RoomScheduleUtil.formatTimeZone(this.timeZoneValue),
                () => this.openTimeZonePicker())
              this.membersRow()
            }
            .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 4 }).borderRadius(12).backgroundColor($r('app.color.roomkit_bg_surface'))

            if (!this.isEditMode) {
              Column() {
                this.switchRow(RoomResources.string('roomkit_schedule_room_password'), () => this.passwordEnabled, (value: boolean) => this.togglePassword(value))
                if (this.passwordEnabled) {
                  Row({ space: 16 }) {
                    this.titleLabel(RoomResources.string('roomkit_schedule_password'))
                    TextInput({ text: this.password, placeholder: RoomResources.string('roomkit_schedule_password_hint') })
                      .layoutWeight(1).height(32).padding(0).backgroundColor(Color.Transparent).textAlign(TextAlign.End)
                      .fontSize(15).fontColor($r('app.color.roomkit_fg_secondary')).placeholderColor($r('app.color.roomkit_fg_tertiary'))
                      .type(InputType.Number).maxLength(6).onChange((value: string) => this.password = value)
                  }
                  .width('100%').height(48)
                }
              }
              .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 4 }).borderRadius(12).backgroundColor($r('app.color.roomkit_bg_surface'))
              Column() {
                this.switchRow(RoomResources.string('roomkit_schedule_option_mute_all'), () => this.microphoneOff, (value: boolean) => this.microphoneOff = value)
                this.switchRow(RoomResources.string('roomkit_schedule_mute_video'), () => this.cameraOff, (value: boolean) => this.cameraOff = value)
              }
              .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 4 }).borderRadius(12).backgroundColor($r('app.color.roomkit_bg_surface'))
            }
          }
          .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 16 })
        }
        .layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)

        Row() {
          Button(RoomResources.string(this.isEditMode ? 'roomkit_pre_room_save_meeting' : 'roomkit_schedule_title'))
            .layoutWeight(1).height(48).fontSize(15).fontWeight(FontWeight.Normal).fontColor($r('app.color.roomkit_fg_on_accent'))
            .backgroundColor($r('app.color.roomkit_accent')).borderRadius(12).enabled(!this.isSubmitting && !this.isLoadingAttendees && (!this.isEditMode || this.controller.editingRoomInfo !== undefined))
            .onClick(() => this.controller.submit(this.passwordEnabled, this.password, this.microphoneOff, this.cameraOff))
        }
        .width('100%').padding({ left: 16, right: 16, top: 8, bottom: this.safeBottom + 20 })
      }
      .width('100%').height('100%').backgroundColor($r('app.color.roomkit_bg_canvas'))

      RoomWheelPicker({ visible: this.pickerVisible,
        title: RoomResources.string(this.pickerKind === 'start' ? 'roomkit_schedule_start_time'
          : this.pickerKind === 'duration' ? 'roomkit_schedule_duration' : 'roomkit_schedule_timezone'),
        columns: this.pickerColumns, selectedIndexes: this.pickerSelected, flexWeights: this.pickerFlex,
        onConfirm: (indexes: number[]) => this.handlePicker(indexes), onDismiss: () => this.pickerVisible = false })
      RoomUserPicker({ visible: this.userPickerVisible, initialAttendees: this.attendees,
        onConfirm: (attendees: RoomUser[]) => {
          this.controller.attendees = attendees.filter((user: RoomUser) => user.userID !== this.controller.localUserID())
          this.controller.publish()
        }, onDismiss: () => this.userPickerVisible = false })
    }
    .width('100%').height('100%')
    .onClick(() => this.closeKeyboard())
  }
}
