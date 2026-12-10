#!/bin/zsh
#
# Captures de l'iPhone Duo, en relecture (données figées à 9:41), un écran à la fois.
#
#   Scripts/capture/duo.sh <ferme|ouvert> <fr|en|de> <dossier> [écrans…]
#
# La pose (fermé, ouvert) se règle à la main dans DeviceHub : ce script ne fait que capturer
# l'écran allumé (extérieur 1398 × 2034, intérieur 2007 × 2853). N'écrase jamais une capture.
# Le simulateur Duo est lourd : entre deux écrans, le script attend que la charge du Mac retombe,
# et s'arrête si elle reste au-dessus de 300 pendant une minute.

set -u
ROOT=${0:A:h:h:h}
U=09F065AA-0547-439A-8838-540BF973971B   # « tpg Capture Duo »
B=com.loristhomas.tpgNext
POSE=$1 lang=$2 OUT="$3/$POSE"; shift 3
if (( $# )); then SCREENS=("$@"); else SCREENS=(accueil arret ligne trajets suivi itineraire detail carte filtre); fi
APP=$(find "$ROOT/build/capture/Build/Products" -maxdepth 2 -name 'tpg Next.app' -path '*iphonesimulator*' | head -1)
TMP=$(mktemp -d)

case $lang in
  fr) L=(-AppleLanguages "(fr)" -AppleLocale fr_CH); NAMES="Travail,Sport";;
  en) L=(-AppleLanguages "(en)" -AppleLocale en_CH); NAMES="Work,Sport";;
  de) L=(-AppleLanguages "(de)" -AppleLocale de_CH); NAMES="Arbeit,Sport";;
esac

load() { sysctl -n vm.loadavg | awk '{print int($2)}'; }

# Attend que la charge passe sous 40 ; abandonne si elle reste au-dessus de 300 une minute.
calm() {
  local high=0
  while [ $(load) -ge 40 ]; do
    if [ $(load) -ge 300 ]; then high=$((high + 1)); else high=0; fi
    if [ $high -ge 6 ]; then
      echo "charge $(load) depuis une minute : arrêt"
      xcrun simctl terminate $U $B 2>/dev/null
      exit 1
    fi
    sleep 10
  done
}

# L'écran allumé : l'intérieur si l'app y dessine, sinon l'extérieur.
display() {
  local want=1398
  [[ $POSE == ouvert ]] && want=2007
  xcrun simctl io $U enumerate | awk -v w="Default width: $want" '/UUID:/{u=$2} index($0, w){print u; exit}'
}

launch() {
  local wait=$1; shift
  xcrun simctl terminate $U $B 2>/dev/null
  SIMCTL_CHILD_TPG_DEBUG_URLS="$*" xcrun simctl launch $U $B -CaptureMode $L >/dev/null
  sleep $wait
}

shot() {
  local out="$OUT/$1.png" wait=$2; shift 2
  if [[ -e $out ]]; then echo "existe déjà, gardée : $out"; return; fi
  calm
  launch $wait "$@"
  xcrun simctl io $U screenshot --display=$(display) $TMP/s.png >/dev/null 2>&1
  mkdir -p "$OUT"; cp $TMP/s.png "$out" && echo "ok $1 (charge $(load))"
}

calm
xcrun simctl boot $U 2>/dev/null; xcrun simctl bootstatus $U >/dev/null
calm
xcrun simctl status_bar $U override --time "9:41" --batteryState discharging --batteryLevel 100 \
  --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --operatorName ""
xcrun simctl location $U set 46.2016,6.1535
xcrun simctl uninstall $U $B 2>/dev/null; xcrun simctl install $U "$APP"
xcrun simctl privacy $U grant location-always $B
for setting in "ShowWelcome -bool false" "LastSeenWhatsNew -string 1.2" "NotificationAsked -bool true" "ICloudSync -bool false"; do
  xcrun simctl spawn $U defaults write $B ${=setting}
done
calm
launch 35 "tpgnext://seed?names=$NAMES"
xcrun simctl spawn $U defaults write $B HomeSectionsOrder -string "nextTrip,favorites,departures,places,map"

R="sloid=ch:1:sloid:87061&name=Gen%C3%A8ve%2C%20Rive"
TRIP="sloid=ch:1:sloid:92775&from=ch:1:sloid:87437"
if [[ $POSE == ferme ]]; then PITCH=40; DIST=950; else PITCH=30; DIST=1150; fi
for screen in $SCREENS; do
  case $screen in
    accueil)    shot 01-accueil 30 "tpgnext://tab?name=home";;
    arret)      shot 03-arret 30 "tpgnext://stop?$R";;
    ligne)      shot 04-ligne 30 "tpgnext://firstline?sloid=ch:1:sloid:87061&line=12";;
    trajets)    shot 05-trajets 30 "tpgnext://tab?name=trips";;
    suivi)      shot 06-suivi 30 "tpgnext://sheet?name=live";;
    itineraire) shot 07-itineraire 35 "tpgnext://quicktrip?$TRIP&select=1";;
    detail)     [[ $POSE == ferme ]] && shot 08-itineraire-detail 40 "tpgnext://quicktrip?$TRIP&open=1";;
    carte)      shot 09-carte 30 "tpgnext://quaymap?sloid=ch:1:sloid:87387&quay=A&pitch=$PITCH&distance=$DIST";;
    filtre)     shot 10-filtre 30 "tpgnext://stop?sloid=ch:1:sloid:87057&name=Gen%C3%A8ve%2C%20gare%20Cornavin&grouped=1&count=120&filter=1:Trois,5:Vallard,8:douane,9:Belle&open=5";;
  esac
done
xcrun simctl terminate $U $B 2>/dev/null
xcrun simctl spawn $U log show --last 20m --style compact --predicate 'eventMessage BEGINSWITH "Capture : "' 2>/dev/null \
  | grep "Capture : " | sort | uniq -c || echo "aucune requête manquante"
echo "fini $POSE $lang"
rm -rf $TMP
