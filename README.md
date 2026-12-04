# Next Gen 11+ (iOS)

Native iPhone and iPad shell for https://nextgenlearninguk.com.

- `NextGen/ShellView.swift`: WKWebView that loads the website, keeps Next Gen pages inside the app and opens everything else outside it.
- `NextGen/IAPStore.swift`: Apple In-App Purchase (StoreKit 2). The website talks to it through `window.webkit.messageHandlers.ngIap`; signed transactions are verified on the server (`stripeCheckout` function, `action: "apple"`).
- Built on Codemagic (`codemagic.yaml`, workflow `nextgen-ios`). `prepare.sh` builds the icon and asset catalog, then XcodeGen generates the project from `project.yml`.

Subscriptions (one group, "Next Gen"): `com.nextgenlearninguk.full.monthly`, `com.nextgenlearninguk.mock.monthly`, `com.nextgenlearninguk.mock.6months`.
