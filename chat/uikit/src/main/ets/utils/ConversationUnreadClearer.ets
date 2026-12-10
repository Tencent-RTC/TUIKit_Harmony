import {
  CompletionHandler,
  ConversationInfo,
  ConversationListStore,
  ConversationLoadOption,
  ConversationMarkType
} from '@tencentcloud/atomicxcore';
import { CompletionHandlerAdapter } from '@tencentcloud/atomicx/src/main/ets/basecomponent/utils/CompletionHandlers';

const TAG: string = 'ConversationUnreadClearer';
const PAGE_SIZE: number = 100;
const UNMARK_BATCH_SIZE: number = 100;

export class ConversationUnreadClearer {
  private static markedConversationQueryStore?: ConversationListStore;

  private static getMarkedConversationQueryStore(): ConversationListStore {
    if (!ConversationUnreadClearer.markedConversationQueryStore) {
      ConversationUnreadClearer.markedConversationQueryStore = ConversationListStore.create();
    }
    return ConversationUnreadClearer.markedConversationQueryStore;
  }

  static clearAllUnread(store: ConversationListStore, completion?: CompletionHandler): void {
    ConversationUnreadClearer.loadAllMarkedConversationIDs((conversationIDs: string[]) => {
      console.info(`[${TAG}] clear all unread, marked=${conversationIDs.length}`);
      ConversationUnreadClearer.unmarkConversations(store, conversationIDs, 0, () => {
        store.clearConversationUnreadCount('', completion);
      });
    });
  }

  private static loadAllMarkedConversationIDs(onFinished: (conversationIDs: string[]) => void): void {
    const queryStore = ConversationUnreadClearer.getMarkedConversationQueryStore();
    queryStore.loadConversations(
      new ConversationLoadOption(PAGE_SIZE, ConversationMarkType.unread),
      new CompletionHandlerAdapter(() => {
        ConversationUnreadClearer.loadRemainingPages(queryStore, () => {
          onFinished(ConversationUnreadClearer.collectMarkedConversationIDs(queryStore));
        });
      }, (code: number, desc: string) => {
        console.warn(`[${TAG}] load unread marked conversations failed, code=${code}, desc=${desc}`);
        onFinished([]);
      })
    );
  }

  private static loadRemainingPages(queryStore: ConversationListStore, onFinished: () => void): void {
    if (!queryStore.state.hasMoreConversations) {
      onFinished();
      return;
    }
    queryStore.loadMoreConversations(new CompletionHandlerAdapter(() => {
      ConversationUnreadClearer.loadRemainingPages(queryStore, onFinished);
    }, (code: number, desc: string) => {
      console.warn(`[${TAG}] load more unread marked conversations failed, code=${code}, desc=${desc}`);
      onFinished();
    }));
  }

  private static collectMarkedConversationIDs(queryStore: ConversationListStore): string[] {
    const allConversations: ConversationInfo[] = queryStore.state.conversationList.getAllData();
    const seen: Set<string> = new Set<string>();
    const ids: string[] = [];
    for (let i = 0; i < allConversations.length; i++) {
      const id = allConversations[i].conversationID;
      if (id && id.length > 0 && !seen.has(id)) {
        seen.add(id);
        ids.push(id);
      }
    }
    return ids;
  }

  private static unmarkConversations(
    store: ConversationListStore,
    conversationIDs: string[],
    start: number,
    onFinished: () => void
  ): void {
    if (start >= conversationIDs.length) {
      onFinished();
      return;
    }
    const end = Math.min(start + UNMARK_BATCH_SIZE, conversationIDs.length);
    const batch = conversationIDs.slice(start, end);
    store.markConversation(
      batch,
      ConversationMarkType.unread,
      false,
      new CompletionHandlerAdapter(() => {
        ConversationUnreadClearer.unmarkConversations(store, conversationIDs, end, onFinished);
      }, (code: number, desc: string) => {
        console.warn(`[${TAG}] unmark unread conversations failed, code=${code}, desc=${desc}`);
        onFinished();
      })
    );
  }
}
