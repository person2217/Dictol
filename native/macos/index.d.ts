export type PanelCallback = (error: Error | null, event: string) => void

export interface SelectionPanelBounds {
  x: number
  y: number
  width: number
  height: number
}

export type LiquidGlassStyle = 'regular' | 'clear'

export interface LiquidGlassOptions {
  cornerRadius?: number
  style?: LiquidGlassStyle
  interactive?: boolean
  tintColor?: string | null
  clipContent?: boolean
}

export declare function isLiquidGlassSupported(): boolean
export declare function attachLiquidGlass(
  nativeWindowHandle: Buffer,
  options?: LiquidGlassOptions
): boolean
export declare function attachSelectionPanelLiquidGlass(
  panelId: number,
  options?: LiquidGlassOptions
): boolean
export declare function isNativeWindowVisible(nativeWindowHandle: Buffer): boolean
export declare function configureElectronPanel(nativeWindowHandle: Buffer): void
export interface SelectionPanelOptions {
  resizable: boolean
  movable: boolean
  level: 'screen-saver' | 'floating'
  ignoresMouseEvents: boolean
  enableLargerThanScreen: boolean
}
export declare function createSelectionPanel(
  nativeWindowHandle: Buffer,
  options: SelectionPanelOptions,
  callback: PanelCallback
): number
export declare function destroySelectionPanel(panelId: number): void
export declare function getSelectionPanelBounds(panelId: number): SelectionPanelBounds
export declare function hideSelectionPanel(panelId: number): void
export declare function selectionPanelState(panelId: number): number
export declare function setSelectionPanelBounds(panelId: number, bounds: SelectionPanelBounds): void
export declare function showSelectionPanel(panelId: number): void
export declare function showSelectionPanelDisableMenu(panelId: number, enabled: boolean): boolean
