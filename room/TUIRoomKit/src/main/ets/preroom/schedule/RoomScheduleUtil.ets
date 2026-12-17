import { RoomInfo } from '@tencentcloud/atomicxcore'
import { RoomKitManagerImpl } from '../../core/impl/RoomKitManagerImpl'
import { RoomResources } from '../../base/util/RoomResources'

export class RoomScheduleUtil {
  static readonly durations: number[] = [15, 30, 45, 60, 120, 180]
  static readonly timeZones: string[] = [
    'UTC-12:00', 'UTC-11:00', 'UTC-10:00', 'UTC-09:00', 'UTC-08:00', 'UTC-07:00',
    'UTC-06:00', 'UTC-05:00', 'UTC-04:00', 'UTC-03:00', 'UTC-02:00', 'UTC-01:00',
    'UTC+00:00', 'UTC+01:00', 'UTC+02:00', 'UTC+03:00', 'UTC+04:00', 'UTC+05:00',
    'UTC+05:30', 'UTC+06:00', 'UTC+07:00', 'UTC+08:00', 'UTC+09:00', 'UTC+10:00',
    'UTC+11:00', 'UTC+12:00',
  ]

  static defaultStartTime(): number {
    const date = new Date(Date.now() + 5 * 60 * 1000)
    date.setSeconds(0, 0)
    date.setMinutes(Math.floor(date.getMinutes() / 5) * 5)
    return date.getTime()
  }

  static offsetMinutes(value: string): number {
    const matched = /^UTC([+-])(\d{2}):(\d{2})$/.exec(value)
    if (matched === null) { return -new Date().getTimezoneOffset() }
    const minutes = Number(matched[2]) * 60 + Number(matched[3])
    return matched[1] === '-' ? -minutes : minutes
  }

  static currentTimeZoneValue(timestamp: number = Date.now()): string {
    const minutes = -new Date(timestamp).getTimezoneOffset()
    const sign = minutes < 0 ? '-' : '+'
    const absolute = Math.abs(minutes)
    return `UTC${sign}${RoomScheduleUtil.pad(Math.floor(absolute / 60))}:${RoomScheduleUtil.pad(absolute % 60)}`
  }

  static dateValue(timestamp: number, timeZone: string = RoomScheduleUtil.currentTimeZoneValue(timestamp)): string {
    const shifted = new Date(timestamp + RoomScheduleUtil.offsetMinutes(timeZone) * 60 * 1000)
    return `${shifted.getUTCFullYear()}-${RoomScheduleUtil.pad(shifted.getUTCMonth() + 1)}-${RoomScheduleUtil.pad(shifted.getUTCDate())}`
  }

  static hour(timestamp: number, timeZone: string): number {
    return new Date(timestamp + RoomScheduleUtil.offsetMinutes(timeZone) * 60 * 1000).getUTCHours()
  }

  static minute(timestamp: number, timeZone: string): number {
    return new Date(timestamp + RoomScheduleUtil.offsetMinutes(timeZone) * 60 * 1000).getUTCMinutes()
  }

  static timestamp(value: string, hour: number, minute: number, timeZone: string): number {
    const parts = value.split('-').map((part: string) => Number(part))
    if (parts.length !== 3) { return Date.now() }
    const utc = Date.UTC(parts[0], parts[1] - 1, parts[2], hour, minute, 0, 0)
    return utc - RoomScheduleUtil.offsetMinutes(timeZone) * 60 * 1000
  }

  static dateOptions(timeZone: string): string[] {
    const result: string[] = []
    const shiftedNow = Date.now() + RoomScheduleUtil.offsetMinutes(timeZone) * 60 * 1000
    const now = new Date(shiftedNow)
    const noon = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate(), 12)
    for (let index = 0; index < 14; index++) {
      const timestamp = noon + index * 24 * 60 * 60 * 1000 - RoomScheduleUtil.offsetMinutes(timeZone) * 60 * 1000
      result.push(RoomScheduleUtil.dateValue(timestamp, timeZone))
    }
    return result
  }

  static pad(value: number): string { return value.toString().padStart(2, '0') }

  private static readonly months: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
  private static readonly weekdaysEn: string[] = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
  private static readonly weekdaysZh: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六']

  private static parts(timestamp: number, timeZone?: string): number[] {
    const zoned = timeZone !== undefined
    const date = new Date(timestamp + (timeZone !== undefined ? RoomScheduleUtil.offsetMinutes(timeZone) * 60 * 1000 : 0))
    return [
      zoned ? date.getUTCFullYear() : date.getFullYear(),
      zoned ? date.getUTCMonth() : date.getMonth(),
      zoned ? date.getUTCDate() : date.getDate(),
      zoned ? date.getUTCHours() : date.getHours(),
      zoned ? date.getUTCMinutes() : date.getMinutes(),
      zoned ? date.getUTCDay() : date.getDay(),
    ]
  }

  static formatDateTime(timestamp: number, timeZone?: string): string {
    const parts = RoomScheduleUtil.parts(timestamp, timeZone)
    const time = `${RoomScheduleUtil.pad(parts[3])}:${RoomScheduleUtil.pad(parts[4])}`
    if (RoomResources.isChinese()) { return `${parts[0]}年${parts[1] + 1}月${parts[2]}日 ${time}` }
    return `${RoomScheduleUtil.months[parts[1]]} ${parts[2]}, ${parts[0]} ${time}`
  }

  static formatDateGroup(timestamp: number, timeZone?: string): string {
    const parts = RoomScheduleUtil.parts(timestamp, timeZone)
    const weekday = RoomResources.isChinese() ? RoomScheduleUtil.weekdaysZh[parts[5]] : RoomScheduleUtil.weekdaysEn[parts[5]]
    return RoomResources.isChinese() ? `${parts[1] + 1}月${parts[2]}日 ${weekday}` : `${parts[1] + 1}/${parts[2]} ${weekday}`
  }

  static formatPickerDate(value: string, timeZone: string): string {
    return RoomScheduleUtil.formatDateGroup(RoomScheduleUtil.timestamp(value, 12, 0, timeZone), timeZone)
  }

  static formatTime(seconds: number): string {
    const date = new Date(seconds * 1000)
    return `${RoomScheduleUtil.pad(date.getHours())}:${RoomScheduleUtil.pad(date.getMinutes())}`
  }

  static formatDuration(totalMinutes: number): string {
    const safe = Math.max(0, totalMinutes)
    const hours = Math.floor(safe / 60)
    const minutes = safe % 60
    const hourText = RoomResources.string(hours === 1 ? 'roomkit_schedule_duration_hour' : 'roomkit_schedule_duration_hours').replace('%1$s', hours.toString())
    const minuteText = RoomResources.string('roomkit_schedule_duration_minutes').replace('%1$s', minutes.toString())
    if (hours === 0) { return minuteText }
    if (minutes === 0) { return hourText }
    return `${hourText} ${minuteText}`
  }

  static formatTimeZone(value: string): string {
    if (!RoomScheduleUtil.timeZones.includes(value)) { return value }
    const suffix = value.replace('UTC+', 'utcp').replace('UTC-', 'utcm').replace(':', '_')
    const key = `roomkit_schedule_tz_${suffix}`
    const localized = RoomResources.string(key)
    return localized === key ? value : localized
  }

  static formatRoomID(roomID: string): string {
    const raw = roomID.replace(/\s/g, '')
    const parts: string[] = []
    for (let index = 0; index < raw.length; index += 3) { parts.push(raw.substring(index, index + 3)) }
    return parts.join(' ')
  }

  static invitationText(info: RoomInfo, roomID: string): string {
    const separator = RoomResources.string('roomkit_schedule_label_separator')
    const lines: string[] = [
      `${RoomResources.string('roomkit_pre_room_meeting_name')}${separator}${info.roomName}`,
      `${RoomResources.string('roomkit_schedule_start_time')}${separator}${RoomScheduleUtil.formatDateTime(info.scheduledStartTime * 1000)}`,
      `${RoomResources.string('roomkit_invitation_room_id')}${separator}${RoomScheduleUtil.formatRoomID(info.roomID.length > 0 ? info.roomID : roomID)}`,
    ]
    if ((info.password ?? '').length > 0) { lines.push(`${RoomResources.string('roomkit_schedule_password')}${separator}${info.password}`) }
    const shareLink = RoomKitManagerImpl.instance?.shareLinkFor(info.roomID.length > 0 ? info.roomID : roomID) ?? ''
    if (shareLink.length > 0) { lines.push(`${RoomResources.string('roomkit_invitation_link')}${separator}${shareLink}`) }
    return lines.join('\n')
  }
}
