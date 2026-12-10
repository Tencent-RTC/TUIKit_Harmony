import { MessageRenderContext } from '../context/MessageRenderContext';

export type CustomMessageTextProvider = (customData: string) => string | Resource;

export class CustomMessageRendererRegistry {
  private static renderers: Map<string, WrappedBuilder<[MessageRenderContext]>> =
    new Map<string, WrappedBuilder<[MessageRenderContext]>>();
  private static summaries: Map<string, CustomMessageTextProvider> = new Map<string, CustomMessageTextProvider>();
  private static systemTips: Map<string, CustomMessageTextProvider> = new Map<string, CustomMessageTextProvider>();

  static register(businessID: string, builder: WrappedBuilder<[MessageRenderContext]>,
    summary?: CustomMessageTextProvider): void {
    if (businessID.length === 0) {
      return;
    }
    CustomMessageRendererRegistry.renderers.set(businessID, builder);
    if (summary !== undefined) {
      CustomMessageRendererRegistry.summaries.set(businessID, summary);
    }
  }

  static registerSystemTip(businessID: string, provider: CustomMessageTextProvider): void {
    if (businessID.length === 0) {
      return;
    }
    CustomMessageRendererRegistry.systemTips.set(businessID, provider);
    CustomMessageRendererRegistry.summaries.set(businessID, provider);
  }

  static get(businessID: string): WrappedBuilder<[MessageRenderContext]> | undefined {
    return CustomMessageRendererRegistry.renderers.get(businessID);
  }

  static getSystemTip(businessID: string): CustomMessageTextProvider | undefined {
    return CustomMessageRendererRegistry.systemTips.get(businessID);
  }

  static getSummary(businessID: string): CustomMessageTextProvider | undefined {
    return CustomMessageRendererRegistry.summaries.get(businessID);
  }
}
