# Submitting Carina Glide

Everything is automated except two things Apple only allows on the web.

## 1. Create the app record (App Store Connect › Apps › + › New App)

| Field | Value |
|---|---|
| Platforms | iOS |
| Name | Carina Glide |
| Primary language | English (U.S.) |
| Bundle ID | Carina Glide - com.jirofeingold.carinaglide (already registered) |
| SKU | com.jirofeingold.carinaglide |
| User access | Full access |

## 2. App Privacy (the new app › App Privacy)

Get Started › "No, we do not collect data from this app" › Save › Publish.
The privacy policy URL is filled in by the listing upload:
https://jiroikedafeingold.github.io/carina-glide/privacy.html

## 3. Ship it

```sh
Scripts/ship.sh
```

That sets the price (free), availability (all territories), content rights, the 4+ age rating
answers, and a TestFlight internal group with you in it; archives and uploads build to TestFlight;
uploads the listing, review notes and screenshots; then submits the version for review with
automatic release after approval.

Listing text lives in `fastlane/metadata/`, screenshots in `fastlane/screenshots/en-US/`
(iPhone 6.9" 1320x2868 and iPad 13" 2752x2064).
