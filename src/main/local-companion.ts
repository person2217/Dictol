import { readFile } from 'node:fs/promises'
import { join } from 'node:path'

const windowsDeviceName = /^(?:con|prn|aux|nul|com[1-9¹²³]|lpt[1-9¹²³]) *(?:\.|$)/i

// MDD 键可以包含当前文件系统不允许的文件名字符。
export function isLocalCompanionPath(resourcePath: string, platform = process.platform): boolean {
  if (resourcePath.includes('\\') || resourcePath.includes('\0')) return false
  return resourcePath.split('/').every((part) => {
    if (!part || part === '.' || part === '..') return false
    if (platform !== 'win32') return true
    return (
      !/[<>:"|?*]|[. ]$/.test(part) &&
      !windowsDeviceName.test(part) &&
      !Array.from(part).some((char) => char.charCodeAt(0) < 32)
    )
  })
}

export async function readLocalCompanion(
  directory: string,
  resourcePath: string
): Promise<Buffer | null> {
  if (!isLocalCompanionPath(resourcePath)) return null

  try {
    return await readFile(join(directory, resourcePath))
  } catch (error) {
    const code = (error as NodeJS.ErrnoException).code
    if (
      code === 'ENOENT' ||
      code === 'EISDIR' ||
      code === 'ENOTDIR' ||
      code === 'ENAMETOOLONG' ||
      code === 'EINVAL'
    )
      return null
    throw error
  }
}
