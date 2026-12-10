#!/bin/zsh
#
# iPhone Duo, captures à la main : prépare le simulateur, puis ouvre un écran avec les données
# figées à 9:41 (mode capture, sans réseau).
#
#   Scripts/capture/duo-page.sh prep [fr|en|de]      app réinstallée, barre d'état à 9:41, données
#   Scripts/capture/duo-page.sh <écran> [fr|en|de]    ouvre l'écran (relance l'app)
#
# Écrans : accueil, arret, ligne, trajets, suivi, itineraire, detail, carte, carte-ouvert, filtre.
# La pose (fermé, ouvert) se règle dans DeviceHub, la capture aussi (⌘S).

set -u
ROOT=${0:A:h:h:h}
U=09F065AA-0547-439A-8838-540BF973971B   # « tpg Capture Duo »
B=com.loristhomas.tpgNext
page=${1:-} lang=${2:-fr}

case $lang in
  fr) L=(-AppleLanguages "(fr)" -AppleLocale fr_CH); NAMES="Travail,Sport";;
  en) L=(-AppleLanguages "(en)" -AppleLocale en_CH); NAMES="Work,Sport";;
  de) L=(-AppleLanguages "(de)" -AppleLocale de_CH); NAMES="Arbeit,Sport";;
  *) echo "langue inconnue : $lang"; exit 1;;
esac

launch() {
  xcrun simctl terminate $U $B 2>/dev/null
  SIMCTL_CHILD_TPG_DEBUG_URLS="$*" xcrun simctl launch $U $B -CaptureMode $L >/dev/null
}

R="sloid=ch:1:sloid:87061&name=Gen%C3%A8ve%2C%20Rive"
TRIP="sloid=ch:1:sloid:92775&from=ch:1:sloid:87437"

case $page in
  prep)
    APP=$(find "$ROOT/build/capture/Build/Products" -maxdepth 2 -name 'tpg Next.app' -path '*iphonesimulator*' | head -1)
    xcrun simctl boot $U 2>/dev/null; xcrun simctl bootstatus $U >/dev/null
    xcrun simctl status_bar $U override --time "9:41" --batteryState discharging --batteryLevel 100 \
      --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --operatorName ""
    xcrun simctl location $U set 46.2016,6.1535
    xcrun simctl uninstall $U $B 2>/dev/null; xcrun simctl install $U "$APP"
    xcrun simctl privacy $U grant location-always $B
    for setting in "ShowWelcome -bool false" "LastSeenWhatsNew -string 1.2" "NotificationAsked -bool true" "ICloudSync -bool false"; do
      xcrun simctl spawn $U defaults write $B ${=setting}
    done
    echo "Données de démonstration…"
    launch "tpgnext://seed?names=$NAMES"
    sleep 35
    xcrun simctl spawn $U defaults write $B HomeSectionsOrder -string "nextTrip,favorites,departures,places,map"
    launch "tpgnext://tab?name=home"
    echo "Prêt : accueil ouvert."
    ;;
  accueil)      launch "tpgnext://tab?name=home";;
  arret)        launch "tpgnext://stop?$R";;
  ligne)        launch "tpgnext://firstline?sloid=ch:1:sloid:87061&line=12";;
  trajets)      launch "tpgnext://tab?name=trips";;
  suivi)        launch "tpgnext://sheet?name=live";;
  itineraire)   launch "tpgnext://quicktrip?$TRIP&select=1";;
  detail)       launch "tpgnext://quicktrip?$TRIP&open=1";;
  carte)        launch "tpgnext://quaymap?sloid=ch:1:sloid:87387&quay=A&pitch=40&distance=950";;
  carte-ouvert) launch "tpgnext://quaymap?sloid=ch:1:sloid:87387&quay=A&pitch=30&distance=1150";;
  filtre)       launch "tpgnext://stop?sloid=ch:1:sloid:87057&name=Gen%C3%A8ve%2C%20gare%20Cornavin&grouped=1&count=120&filter=1:Trois,5:Vallard,8:douane,9:Belle&open=5";;
  *) sed -n '3,11p' $0;;
esac
