import { MessageInfo, ImageMessagePayload, VideoMessagePayload, MessageListStore, MessageType, MessageListState } from '@tencentcloud/atomicxcore';
import { MessageActionStore, MediaQuality } from '@tencentcloud/atomicxcore';
import { ImageSizeUtil, ThemeState } from '../../basecomponent/Index';
import { ImageSourceType, ImageElement, ImageViewerWidgetDialog } from '../../imageviewer/Index';
import common from '@ohos.app.ability.common';
import { MessageListStyleProtocol } from '../config/MessageListConfig';
import { MessageRenderContext } from '../context/MessageRenderContext';

const IMAGE_BUBBLE_CORNER_RADIUS: number = 12;

function toLocalUri(path?: string): string {
  if (!path) {
    return '';
  }
  if (path.startsWith('file://') || path.startsWith('http://') || path.startsWith('https://') || path.startsWith('datashare://')) {
    return path;
  }
  if (path.startsWith('/')) {
    return 'file://' + path;
  }
  return path;
}

function takeNonBlank(value?: string): string {
  return value && value.length > 0 ? value : '';
}

function resolveDisplayImageSource(payload?: ImageMessagePayload): string {
  if (!payload) {
    return '';
  }
  return takeNonBlank(payload.originalImagePath)
    || takeNonBlank(payload.largeImagePath)
    || takeNonBlank(payload.largeImageURL)
    || takeNonBlank(payload.originalImageURL)
    || takeNonBlank(payload.thumbImagePath)
    || takeNonBlank(payload.thumbImageURL);
}

/**
 * Display URI (local file:// or remote URL) of an image message, shared with previews outside the list
 * (e.g. 02-13 read receipt detail).
 */
export function resolveImageMessageDisplayUri(payload?: ImageMessagePayload): string {
  return toLocalUri(resolveDisplayImageSource(payload));
}

function isRemoteUrl(value?: string): boolean {
  if (!value) {
    return false;
  }
  return value.startsWith('http://') || value.startsWith('https://');
}

@Component
export struct ImageMessageViewContent {
  @ObjectLink messagePayload: ImageMessagePayload;
  @ObjectLink message: MessageInfo;
  @ObjectLink messageListStore: MessageListStore;
  @Prop config?: MessageListStyleProtocol = undefined;
  @Prop isInMergedDetailView: boolean = false;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  private context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
  private imageViewerDialogController?: CustomDialogController;

  getImageSize(): SizeOptions {
    return ImageSizeUtil.calculateMediaBubbleSize(this.messagePayload.originalImageWidth,
      this.messagePayload.originalImageHeight);
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      if (resolveDisplayImageSource(this.messagePayload).length > 0) {
        Image(toLocalUri(resolveDisplayImageSource(this.messagePayload)))
          .interpolation(ImageInterpolation.High)
          .objectFit(ImageFit.Cover)
          .size({ width: `${this.getImageSize().width}vp`, height: `${this.getImageSize().height}vp` })
          .draggable(false)
          .onClick(() => {
            const source = resolveDisplayImageSource(this.messagePayload);
            const sourceType = isRemoteUrl(source) ? ImageSourceType.URL : ImageSourceType.LOCAL;
            this.openImageViewer(sourceType, sourceType === ImageSourceType.LOCAL ? toLocalUri(source) : source);
          })
      } else {
        Image($rawfile('basecomponent/common_image_replace_icon.png'))
          .size({ width: `${this.getImageSize().width}vp`, height: `${this.getImageSize().height}vp` })
          .backgroundColor('#F2F2F2')
      }

    }
    .size({ width: `${this.getImageSize().width}vp`, height: `${this.getImageSize().height}vp` })
    .borderRadius(IMAGE_BUBBLE_CORNER_RADIUS)
    .clip(true)
  }

  public requestImageDownload() {
    if (!this.message || !this.message.msgID) {
      return;
    }
    const actionStore = MessageActionStore.create(this.message);
    actionStore.downloadMedia(MediaQuality.ORIGINAL);
  }

  private collectImageElements(msgIdOut?: string[]): ImageElement[] {
    const imageElements: ImageElement[] = [];
    const messageListState: MessageListState | undefined = this.messageListStore?.state;
    const messageList: MessageInfo[] = messageListState?.messageList ?? [];
    for (let i = 0; i < messageList.length; i++) {
      const msg = messageList[i];
      if (msg && msg.messageType === MessageType.IMAGE && msg.messagePayload) {
        const body = msg.messagePayload as ImageMessagePayload;
        const localOriginPath = takeNonBlank(body.originalImagePath);
        const originUrl = takeNonBlank(body.originalImageURL);
        let pushed = false;
        if (localOriginPath.length > 0) {
          imageElements.push({
            data: toLocalUri(localOriginPath),
            type: ImageSourceType.LOCAL,
            width: body.originalImageWidth || 0,
            height: body.originalImageHeight || 0
          });
          pushed = true;
        } else if (originUrl.length > 0) {
          imageElements.push({
            data: originUrl,
            type: ImageSourceType.URL,
            width: body.originalImageWidth || 0,
            height: body.originalImageHeight || 0
          });
          pushed = true;
        } else {
          const fallbackLocal = takeNonBlank(body.largeImagePath) || takeNonBlank(body.thumbImagePath);
          if (fallbackLocal.length > 0) {
            imageElements.push({
              data: toLocalUri(fallbackLocal),
              type: ImageSourceType.LOCAL,
              width: body.originalImageWidth || 0,
              height: body.originalImageHeight || 0
            });
            pushed = true;
          } else {
            const fallbackRemote = takeNonBlank(body.largeImageURL) || takeNonBlank(body.thumbImageURL);
            if (fallbackRemote.length > 0) {
              imageElements.push({
                data: fallbackRemote,
                type: ImageSourceType.URL,
                width: body.originalImageWidth || 0,
                height: body.originalImageHeight || 0
              });
              pushed = true;
            }
          }
        }
        if (pushed && msgIdOut) {
          msgIdOut.push(msg.msgID ?? '');
        }
      } else if (msg && msg.messageType === MessageType.VIDEO && msg.messagePayload) {
        const body = msg.messagePayload as VideoMessagePayload;
        const snapshotLocal = takeNonBlank(body.videoSnapshotPath);
        const snapshotRemote = takeNonBlank(body.videoSnapshotURL);
        const cover = snapshotLocal.length > 0 ? toLocalUri(snapshotLocal) : snapshotRemote;
        if (cover.length === 0) {
          continue;
        }
        imageElements.push({
          data: cover,
          type: snapshotLocal.length > 0 ? ImageSourceType.LOCAL : ImageSourceType.URL,
          width: body.videoSnapshotWidth || 0,
          height: body.videoSnapshotHeight || 0,
          videoData: {
            thumbnailPath: cover,
            videoPath: takeNonBlank(body.videoPath) || takeNonBlank(body.videoURL),
            width: body.videoSnapshotWidth,
            height: body.videoSnapshotHeight,
            duration: body.videoDuration,
            messageInfo: msg,
            messageListStore: this.messageListStore
          }
        });
        if (msgIdOut) {
          msgIdOut.push(msg.msgID ?? '');
        }
      }
    }
    return imageElements;
  }

  private findIndexByMsgID(msgIDs: string[], targetMsgID: string): number {
    if (!targetMsgID) {
      return 0;
    }
    for (let i = 0; i < msgIDs.length; i++) {
      if (msgIDs[i] === targetMsgID) {
        return i;
      }
    }
    return 0;
  }

  private openImageViewer(imageType: ImageSourceType, imagePath: string) {
    const msgIDs: string[] = [];
    const imageElements = this.collectImageElements(msgIDs);
    if (imageElements.length === 0) {
      imageElements.push({
        data: imagePath,
        type: imageType,
        width: this.messagePayload?.originalImageWidth || 0,
        height: this.messagePayload?.originalImageHeight || 0
      });
      msgIDs.push(this.message?.msgID ?? '');
    }
    const initialIndex = this.findIndexByMsgID(msgIDs, this.message?.msgID ?? '');

    try {
      if (this.imageViewerDialogController) {
        this.imageViewerDialogController.close();
        this.imageViewerDialogController = undefined;
      }

      this.imageViewerDialogController = new CustomDialogController({
        builder: ImageViewerWidgetDialog({
          imageElements: imageElements,
          initialIndex: initialIndex,
          onDialogClose: () => {
            this.imageViewerDialogController = undefined;
          }
        }),
        alignment: DialogAlignment.Center,
        customStyle: true,
        autoCancel: false,
        maskColor: 'rgba(0, 0, 0, 0.8)'
      });

      this.imageViewerDialogController.open();
    } catch (error) {
      console.error('[ImageMessageView] Error opening ImageViewer dialog:', error);
    }
  }
}

@Builder
export function ImageMessageView(context: MessageRenderContext) {
  if (context.message && context.message.messagePayload) {
    ImageMessageViewContent({
      message: context.message,
      messagePayload: context.message.messagePayload as ImageMessagePayload,
      messageListStore: context.messageListStore,
      config: context.config,
      isInMergedDetailView: context.isInMergedDetailView ?? false
    })
  }
}
