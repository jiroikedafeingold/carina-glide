# Carina Glide: prompt history

Built in one evening session, from the first prompt at 10:57 PM on Dec 9, 2026 (Pacific) to the
App Store request at 1:37 AM on Dec 10: **2 hours 40 minutes**, plus about 25 minutes of App Store
preparation afterwards. Times below are Pacific.

## Summary

| Measure | Value |
|---|---|
| Prompts | 30 |
| Typed directly | 14 |
| Sent while work was in progress | 8 |
| Sent while work was in progress and only seen by a testing helper | 8 |
| Average gap between prompts | about 5.5 minutes |
| Busiest hour | 12–1 AM, 14 prompts |
| Commits to GitHub by the App Store request | 20 |
| Swift code at that point | 14 files, about 2,400 lines |

| Category | Prompts | What it covers |
|---|---|---|
| Core functionality | 4 (13%) | The image viewer, touch gestures, tilt-to-fly navigation, settings and credits |
| UI/UX improvements | 19 (63%) | Feel, feedback, layout, tilt tuning, ornaments, wording, icon, one bug fix |
| Project and release | 7 (23%) | Git and GitHub, permissions, App Store and TestFlight |

| Hour | Prompts |
|---|---|
| 10 PM | 1 |
| 11 PM | 4 |
| 12 AM | 14 |
| 1 AM | 11 |

## Every prompt

| # | Time | How it arrived | Category | Prompt |
|---|---|---|---|---|
| 1 | Dec 9 10:57 PM | Typed | Core | I'd like an app to explore this image https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12/STScI-01M9127D0NP9VQR3GVYXKY7AYM.jpg/jcr:content/renditions/100.jpg. It is an image from Nasa of the carina nebula. It is huge but I want the app to help explore it. I want you to first pull down t… |
| 2 | Dec 9 11:02 PM | Sent mid-task | Core | Also two fingers to rotate should work too |
| 3 | Dec 9 11:02 PM | Sent mid-task | UI/UX | Don't make the zooming go too fast but think about an enjoyable zoom into and out of an area. But also it shoudl be responsive enough so it isn't frustrating |
| 4 | Dec 9 11:28 PM | Typed | Core | I'd like you to think of some way to make the controls be innovative. I would love to figure out some way to make the zooming by tilting work but also be able to move around in side to side movements. Try to think of a system or scheme that would make that navigation style satisfying to be able to just cruise around… |
| 5 | Dec 9 11:58 PM | Typed | UI/UX | Ok, awesome. I'd like there to be haptics when you hit an edge/limit. Maybe with a very subtle flash on that edge? |
| 6 | Dec 10 12:01 AM | Sent mid-task | UI/UX | I have to tilt the phone too far forward I think the "neutral" angle should be different. Yes, I think you are assuming 0 degrees is "flat". Most of the time this will be held in someones hand. Put in the backlog to make a setting where you can switch from "held" to "tabletop" modes.  |
| 7 | Dec 10 12:04 AM | Mid-task, relayed by a helper | UI/UX | There are areas of the image that are dark. Put a very subtle "here there be dragons" graphic across those areas |
| 8 | Dec 10 12:12 AM | Typed | Core | Name the app Carina Glide and create an icon from the image I've included. Build the settings screen with the option I backlogged, but also to turn off haptics or change the sensitivity of tilting, etc. If there is anything else that might be good to add. Any other settings you'd recommend? Think of a good way to en… |
| 9 | Dec 10 12:18 AM | Sent mid-task | Project | You can edit it to add the icon now and in the future |
| 10 | Dec 10 12:21 AM | Mid-task, relayed by a helper | UI/UX | Also have the "credits" have some text encouraging support for science/space research and point out a statistic of how little Nasa's budget is in perspective. |
| 11 | Dec 10 12:22 AM | Mid-task, relayed by a helper | Project | Exclude the actual image from git, but include some instructions of exactly where to download the image from.  |
| 12 | Dec 10 12:26 AM | Typed | Project | Yes, exclude that file and have the download steps |
| 13 | Dec 10 12:34 AM | Typed | UI/UX | You can do the tiles if that won't cause any problem with Github. Please think about how layout will be on an iPad or iPhone Duo (all screens) |
| 14 | Dec 10 12:40 AM | Mid-task, relayed by a helper | UI/UX | In hand's equilibium point is still too far forward. Please look at research to get the "normal" angles for holding a phone.  |
| 15 | Dec 10 12:49 AM | Typed | Project | Please have all the code on github. Do the ask about the angle you got through the helper. The "here they be dragons" isn't visible |
| 16 | Dec 10 12:51 AM | Sent mid-task | UI/UX | The settings menu doesn't seem to come up if I'm in the most zoomed out state. If I zoom in a little it works. I think it thinks I'm trying to zoom out more? |
| 17 | Dec 10 12:53 AM | Typed | UI/UX | Yes, that is what I pictured |
| 18 | Dec 10 12:56 AM | Typed | UI/UX | Have a little more subtle shimsey with the "here they be dragons". Again not too noticable but something evokative of maps that used to have that on them |
| 19 | Dec 10 12:57 AM | Sent mid-task | UI/UX | Yes, use the classic phrase |
| 20 | Dec 10 1:04 AM | Typed | UI/UX | Compass rose is totally not right, this doesn't have real directions. Make the "Here be dragons" appear both at the top and the bottom of the zoom range. (i.e show it in blank spaced revealed by zooming in and also when viewing the map scrolled out.) Make it a little more subtle and nice |
| 21 | Dec 10 1:10 AM | Mid-task, relayed by a helper | UI/UX | On the ipad and I guess the duo, prompt the user at start for which side is considered bottom. Also on loading remind users to long press for settings.  |
| 22 | Dec 10 1:13 AM | Mid-task, relayed by a helper | UI/UX | I asked for some talking about space/science exploration and a statistic showing how little Nasa's budget costs. Please include this at the start of the settings. |
| 23 | Dec 10 1:19 AM | Typed | UI/UX | Yes, just space exploration (and science in general) are both great for discovery and also aren't big budgets compared to a lot of government. They've brought great pratical scientific benefits. Try to find a nice (tops three sentence) way to say that actually siting real numbers. Did you get my message about iPad o… |
| 24 | Dec 10 1:21 AM | Typed | UI/UX | When using the iPad it was unclear which direction was up. Give a little highlight to show the "bottom" orientation on both iPad and Duo. Allow users to set different "bottom" sides in settings. Pick the default by how a device is oriented when the app loads. |
| 25 | Dec 10 1:23 AM | Sent mid-task | UI/UX | Really increase the saturation of the icon, it looks a little washed out. |
| 26 | Dec 10 1:25 AM | Mid-task, relayed by a helper | UI/UX | Have the blurb of text be in the same region as the "About the Image" in the settings screen. |
| 27 | Dec 10 1:28 AM | Mid-task, relayed by a helper | UI/UX | Add in a setting for momentum (defaulted to on) allowing for slow glides after pinching, zooming, jumping but still having the glides peter out after a little bit. So a subtle effect but avoiding jarring stops. This should be a subtle but nice effect |
| 28 | Dec 10 1:30 AM | Typed | Project | Act on the messages through helpers. |
| 29 | Dec 10 1:36 AM | Typed | Project | First of all, figure out all of the prompts I've given you in creating this app, along with stats about the frequency and "main" app (basic functionality) and "ui/ux improvements". I want total time frame for the app creation (up until this point). Then I want you to go through all of the steps of submitting this ap… |
| 30 | Dec 10 1:37 AM | Sent mid-task | Project | Also set up testflight |
