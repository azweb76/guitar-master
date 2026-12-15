# Release checklist

1. **Apple Developer Program.** App Store and TestFlight need a paid membership. A free personal team can only run the app on your own devices (see `Config/Shared.xcconfig` for turning iCloud off).
2. **iCloud.** On by default with the paid team (672CH36BRP). The first device run or archive registers the container `iCloud.com.danclayton.GuitarMaster` on the team.
3. **Real-guitar check.** Record fixtures in the Listening lab and run the fixture tests (plan, Phase 0 go/no-go). Thresholds are tuned on the synth guitar until then.
4. **App Store Connect.** Create the app with bundle ID `com.danclayton.GuitarMaster`. Fill in the fields from [listing.md](listing.md) and run `python3 docs/app-store/check-lengths.py` after editing the copy.
5. **Privacy.** Publish [privacy-policy.md](privacy-policy.md) at a public URL. App Privacy answer: Data Not Collected. The privacy manifest (`GuitarMaster/PrivacyInfo.xcprivacy`) is in the app.
6. **Version.** Bump `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` in `Config/Shared.xcconfig` (and `Config/Tests.xcconfig`).
7. **Archive and upload.** Run `scripts/testflight.sh`, or in Xcode: scheme GuitarMaster, destination "Any iOS Device", Product → Archive, then Distribute App → App Store Connect. Release builds drop the Files-app sharing that Debug builds use for fixtures. The watch app and the Live Activity widget are embedded automatically; keep `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` in `Config/Widgets.xcconfig` and `Config/Watch.xcconfig` matching the app.
8. **TestFlight.** Export compliance is answered (`ITSAppUsesNonExemptEncryption = NO`). Add yourself as an internal tester and run through a lesson in each track with a real guitar.
9. **Screenshots.** Capture the list in listing.md (iPhone 6.9", iPad 13").
10. **Submit for review** with the review notes from listing.md.
