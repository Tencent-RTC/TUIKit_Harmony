import { AITranscriberStore, TranscriberMessage, TranslationLanguage } from '@tencentcloud/atomicxcore'

export function translatedText(message: TranscriberMessage, roomID: string): string {
  const selfLanguage = AITranscriberStore.create(roomID).transcriberState.selfLanguage as string
  const languages = Object.values(TranslationLanguage) as TranslationLanguage[]
  const language = languages.find((item: TranslationLanguage) => (item as string) === selfLanguage)
  return language === undefined ? '' : message.translationTexts.get(language) ?? ''
}
