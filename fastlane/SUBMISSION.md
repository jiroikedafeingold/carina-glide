# Submitting Carina Glide

Status (Dec 10, 2026, 3:25 AM PT): the app record, listing in 10 languages, screenshots
(iPhone 6.9" and 6.3", iPad 13", iPhone Duo outer display), pricing (free, all territories),
age rating (4+), content rights, review notes and build 12 (1.0.11) are all in App Store Connect,
and build 12 is in TestFlight for the "Carina Glide Testers" internal group.

## What's left (web only; Apple has no API for these)

In App Store Connect › Apps › Carina Glide:

1. **App Privacy** › Get Started › "No, we do not collect data from this app" › Save › **Publish**.
2. **App Information** › complete the two compliance questionnaires Apple shows there
   (one about security, one declaring AI-generated content). Carina Glide has no accounts, no
   network features and no generative AI: it shows a NASA photograph.

## Then submit

```sh
source ~/Projects/AppStoreConnect/credentials.env
python3 -I Scripts/app_store_setup.py submit
```

The open review submission is reused; the script prints any remaining blocker by name.

## Releasing a new build later

`Scripts/ship.sh` runs everything: configure, TestFlight build, listing, Duo screenshots, submit.
