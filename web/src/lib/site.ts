export const siteBasePath = "/rede";

/**
 * Central site configuration for the rede marketing site.
 * Download points at the GitHub Releases page: the app ships as a .zip signed with a
 * stable local identity (not notarized), and update delivery stays on GitHub Releases.
 */

export const site = {
  name: "rede",
  /** public URL once deployed (GitHub Pages project site, used for metadata / OG). */
  url: `https://aslomon.github.io${siteBasePath}`,
  /** GitHub repository (source + releases). */
  github: "https://github.com/aslomon/rede",
  /** Latest release page — the download button links here because asset names carry the version. */
  releases: "https://github.com/aslomon/rede/releases/latest",
  /** Release notes for the version described in the handbook. */
  releaseNotes: "https://github.com/aslomon/rede/releases/tag/v1.3.0",
  /** Download target: the latest release page lists the signed .zip, release.json and appcast.xml. */
  download: "https://github.com/aslomon/rede/releases/latest",
  /** Sparkle auto-update feed (mirrors Info.plist SUFeedURL). Served by GitHub Releases, not by Pages. */
  appcast: "https://github.com/aslomon/rede/releases/latest/download/appcast.xml",
  /** Minimum supported macOS version shown in the UI. */
  minMacOS: "macOS 14",
  license: "MIT",
} as const;

export const locales = ["de", "en"] as const;
export type Locale = (typeof locales)[number];
export const defaultLocale: Locale = "de";

export function isLocale(value: string): value is Locale {
  return (locales as readonly string[]).includes(value);
}
