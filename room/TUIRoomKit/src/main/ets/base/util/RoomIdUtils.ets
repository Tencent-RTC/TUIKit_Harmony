import { RoomStore } from '@tencentcloud/atomicxcore'

export async function generateRoomID(retries: number = 5): Promise<string> {
  const roomID = `${Math.floor(100000 + Math.random() * 900000)}`
  const isUsed: boolean = await RoomStore.shared().getRoomInfo(roomID).then(() => true).catch(() => false)
  if (isUsed && retries > 0) { return await generateRoomID(retries - 1) }
  return roomID
}
