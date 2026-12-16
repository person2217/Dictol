import { BrowserWindow, type Rectangle, type WebContents } from 'electron'
import { EventEmitter } from 'node:events'
import {
  attachSelectionPanelLiquidGlass,
  createSelectionPanel,
  destroySelectionPanel,
  getSelectionPanelBounds,
  hideSelectionPanel,
  selectionPanelState,
  setSelectionPanelBounds,
  showSelectionPanel,
  showSelectionPanelDisableMenu,
  type SelectionPanelOptions,
  type LiquidGlassOptions
} from '@dictol/macos-native'

type NativePanelEvent = 'show' | 'hide' | 'resize' | 'resize-end' | 'move'

/**
 * Presents a hidden Electron BrowserWindow's renderer tree in a genuine AppKit
 * non-activating NSPanel. The BrowserWindow remains the webContents owner; the
 * native panel is the only visible/top-level surface.
 */
export class NativeSelectionPanel extends EventEmitter {
  private readonly panelId: number
  private destroyed = false

  constructor(
    readonly host: BrowserWindow,
    options: SelectionPanelOptions
  ) {
    super()
    this.panelId = createSelectionPanel(
      host.getNativeWindowHandle(),
      options,
      (error: Error | null, event: string) => {
        if (this.destroyed || error || !isNativePanelEvent(event)) return
        // Native geometry events go back to the hidden owner only.
        if (event === 'move' || event === 'resize-end') this.syncHostFrame()
        this.emit(event)
      }
    )
    // Chromium can route focus requests through the hidden BrowserWindow that
    // owns its WebContents. Keep that window unfocusable too.
    host.setFocusable(false)
    host.hide()
    host.once('closed', this.handleHostClosed)
  }

  readonly handleHostClosed = (): void => {
    if (this.destroyed) return
    this.destroyed = true
    try {
      destroySelectionPanel(this.panelId)
    } catch (error) {
      console.error('Failed to destroy native selection panel after host closed', error)
    }
    this.emit('closed')
  }

  get id(): number {
    return this.host.id
  }

  get webContents(): WebContents {
    return this.host.webContents
  }

  isDestroyed(): boolean {
    return this.destroyed || this.host.isDestroyed()
  }

  isVisible(): boolean {
    return !this.isDestroyed() && (selectionPanelState(this.panelId) & 1) !== 0
  }

  isFocused(): boolean {
    return !this.isDestroyed() && (selectionPanelState(this.panelId) & 2) !== 0
  }

  getBounds(): Rectangle {
    return getSelectionPanelBounds(this.panelId)
  }

  getContentBounds(): Rectangle {
    // The borderless panel's content fills its entire frame.
    return this.getBounds()
  }

  getSize(): [number, number] {
    const { width, height } = this.getBounds()
    return [width, height]
  }

  getContentSize(): [number, number] {
    return this.getSize()
  }

  setBounds(bounds: Rectangle, _animate?: boolean): void {
    void _animate
    if (this.isDestroyed()) return
    setSelectionPanelBounds(this.panelId, bounds)
  }

  setSize(width: number, height: number, _animate?: boolean): void {
    void _animate
    const bounds = this.getBounds()
    this.setBounds({ ...bounds, width, height })
  }

  show(): void {
    if (!this.isDestroyed()) showSelectionPanel(this.panelId)
  }

  showInactive(): void {
    this.show()
  }

  hide(): void {
    if (!this.isDestroyed()) hideSelectionPanel(this.panelId)
  }

  showDisableSelectionMenu(enabled: boolean): boolean {
    return !this.isDestroyed() && showSelectionPanelDisableMenu(this.panelId, enabled)
  }

  attachLiquidGlass(options?: LiquidGlassOptions): boolean {
    return !this.isDestroyed() && attachSelectionPanelLiquidGlass(this.panelId, options)
  }

  loadURL(url: string): Promise<void> {
    return this.host.loadURL(url)
  }

  destroy(): void {
    if (this.destroyed) return
    this.destroyed = true
    this.host.removeListener('closed', this.handleHostClosed)
    destroySelectionPanel(this.panelId)
    this.host.destroy()
    this.emit('closed')
    this.removeAllListeners()
  }

  private syncHostFrame(): void {
    if (this.isDestroyed()) return
    const bounds = getSelectionPanelBounds(this.panelId)
    this.host.setBounds(bounds, false)
  }
}

function isNativePanelEvent(value: string): value is NativePanelEvent {
  return (
    value === 'show' ||
    value === 'hide' ||
    value === 'resize' ||
    value === 'resize-end' ||
    value === 'move'
  )
}
