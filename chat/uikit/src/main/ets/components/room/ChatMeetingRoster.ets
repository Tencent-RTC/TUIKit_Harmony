import { ChatMeetingPerson } from './ChatMeetingMessage'

export class ChatMeetingRosterSync {
  private departedMeetings: Set<string> = new Set<string>()
  private requests: Map<string, number> = new Map<string, number>()

  reset(): void {
    this.departedMeetings.clear()
    this.requests.clear()
  }

  markLeft(meetingID: string): void {
    this.departedMeetings.add(meetingID)
  }

  stopTrackingDeparture(meetingID: string): void {
    this.departedMeetings.delete(meetingID)
    this.requests.delete(meetingID)
  }

  hasLeft(meetingID: string): boolean {
    return this.departedMeetings.has(meetingID)
  }

  isLoading(meetingID: string): boolean {
    return this.requests.has(meetingID)
  }

  track(meetingID: string, token: number): void {
    this.requests.set(meetingID, token)
  }

  untrack(meetingID: string, token: number): void {
    if (this.requests.get(meetingID) === token) {
      this.requests.delete(meetingID)
    }
  }

  isTracked(meetingID: string, token: number): boolean {
    return this.requests.get(meetingID) === token
  }
}

export class MeetingRosterPage {
  people: ChatMeetingPerson[]
  cursor: string

  constructor(people: ChatMeetingPerson[], cursor: string) {
    this.people = people
    this.cursor = cursor
  }
}

export function selectOutsideMeetingRoster(previous: ChatMeetingPerson[], incoming: ChatMeetingPerson[],
  count: number, departedUserID: string, complete: boolean): ChatMeetingPerson[] {
  const retained = previous.filter((person: ChatMeetingPerson): boolean => person.id !== departedUserID)
  const byID: Map<string, ChatMeetingPerson> = new Map<string, ChatMeetingPerson>()
  retained.forEach((person: ChatMeetingPerson) => byID.set(person.id, person))
  const merged = incoming.filter((person: ChatMeetingPerson): boolean => person.id !== departedUserID)
    .map((person: ChatMeetingPerson): ChatMeetingPerson => {
      const known = byID.get(person.id)
      return new ChatMeetingPerson(person.id,
        person.name.trim().length > 0 ? person.name : (known?.name ?? ''),
        person.avatar.trim().length > 0 ? person.avatar : (known?.avatar ?? ''))
    })
  const fresh = ChatMeetingPerson.ordered(merged, retained)
  return !complete && fresh.length < count && fresh.length < retained.length ? retained : fresh
}

export async function readMeetingRoster(count: number, departedUserID: string,
  fetchPage: (cursor: string) => Promise<MeetingRosterPage | undefined>): Promise<ChatMeetingPerson[] | undefined> {
  const people: Map<string, ChatMeetingPerson> = new Map<string, ChatMeetingPerson>()
  const cursors: Set<string> = new Set<string>()
  let cursor = ''
  for (let i = 0; i < 10; i++) {
    const page = await fetchPage(cursor)
    if (page === undefined) {
      return undefined
    }
    page.people.forEach((person: ChatMeetingPerson) => {
      if (person.id.length > 0 && person.id !== departedUserID) {
        people.set(person.id, person)
      }
    })
    if (page.cursor.length === 0 || people.size >= count) {
      const result: ChatMeetingPerson[] = []
      people.forEach((person: ChatMeetingPerson) => result.push(person))
      return result
    }
    if (cursors.has(page.cursor)) {
      return undefined
    }
    cursors.add(page.cursor)
    cursor = page.cursor
  }
  return undefined
}
