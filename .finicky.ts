/**
 * Finicky — která aplikace otevírá odkazy v jakém prohlížeči.
 * Docs: https://github.com/johnste/finicky/wiki/Configuration-(v4)
 *
 * Stable Brave is the default; Brave Beta is the exception browser. Exceptions
 * grow one app at a time in BETA_APP_BUNDLE_IDS below: a link clicked in an app
 * listed there opens in Beta, everything else stays in stable Brave.
 *
 * Two application builds instead of two profiles inside one app, because
 * activating an app raises all of its windows in every Space — with both profiles
 * in stable Brave, focusing work dragged the personal window over the terminal on
 * the other display.
 *
 * The default is addressed by bundle id and deliberately carries neither
 * `profile` nor a helper applet. Finicky implements `profile` as
 * `open -n --args --profile-directory=…`, and `-n` makes Chromium open a NEW
 * window every time. Plain `open -b com.brave.Browser <url>` instead drops the
 * URL into the existing normal Brave window as a tab and leaves app-mode/PWA
 * windows alone. Stable Brave has a single profile, so there is nothing to steer:
 * a previous version of this file routed through a `Brave Work Opener.app`
 * applet for that reason, and when the applet went missing every link failed to
 * open.
 *
 * Typecheck: the exported types ship with the app (`.d.ts` inside the bundle).
 * Config changes are picked up automatically on save.
 */
import type {
  BrowserSpecification,
  FinickyConfig,
  UrlMatcher,
} from "/Applications/Finicky.app/Contents/Resources/finicky";

/** The default: stable Brave, its only (Work) profile. */
const BRAVE: BrowserSpecification = {
  name: "com.brave.Browser",
  appType: "bundleId",
};

/** The exception browser: Brave Beta, which has a single profile. */
const BRAVE_BETA: BrowserSpecification = {
  name: "com.brave.Browser.beta",
  appType: "bundleId",
};

/**
 * Apps whose links open in Brave Beta instead of the default stable Brave.
 *
 * This list is the whole point of the config — add one line per app. Matched by
 * bundle id, including its helpers (`<id>.helper`, `<id>.modulehost`, …) via
 * prefix.
 */
const BETA_APP_BUNDLE_IDS = [
  "net.whatsapp.WhatsApp", // WhatsApp — personal chats
] as const;

const opensInBetaApp: UrlMatcher = (_url, { opener }) => {
  const bundleId = opener?.bundleId ?? "";
  return BETA_APP_BUNDLE_IDS.some(
    (id) => bundleId === id || bundleId.startsWith(`${id}.`),
  );
};

/**
 * Slack channels whose links belong to Brave Beta as well.
 *
 * Slack names its windows like `jokes (Channel) - Xplor - Slack`, so the
 * channel is matched from `opener.windowTitle` (Finicky 4.4+, requires
 * Accessibility permission). Channel names are used as regex, so escape
 * anything special (`.`, `+`, `(` …).
 */
const BETA_SLACK_CHANNELS = ["jokes"] as const;

const betaSlackChannelPattern = new RegExp(
  `^(${BETA_SLACK_CHANNELS.join("|")}) \\((?:Channel|DM|Group DM)\\)`,
  "i",
);

const isBetaSlackChannel: UrlMatcher = (_url, { opener }) =>
  opener?.bundleId === "com.tinyspeck.slackmacgap" &&
  betaSlackChannelPattern.test(opener.windowTitle ?? "");

export default {
  // Everything not matched by a handler below opens in stable Brave.
  defaultBrowser: BRAVE,

  options: {
    checkForUpdates: true,
    // Flip to false once you are happy — the log records every visited URL.
    logRequests: true,
    keepRunning: true,
    hideIcon: false,
  },

  handlers: [
    {
      // Links clicked in the Slack channels above go to Brave Beta.
      match: isBetaSlackChannel,
      browser: BRAVE_BETA,
    },
    {
      match: opensInBetaApp,
      browser: BRAVE_BETA,
    },
  ],
} satisfies FinickyConfig;
