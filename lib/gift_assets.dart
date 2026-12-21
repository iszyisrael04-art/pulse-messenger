import 'legendary_catalog.dart';

/// Exactly thirteen LIVE gifts use video: nine Legendary and four Premium.
/// Every other gift is displayed as its still artwork; retired wildlife clips
/// are not part of the active video catalogue.
bool pulseGiftHasVideo(Map event) {
  if (event['notification_only'] == true) return false;
  return pulseLegendaryForEvent(event) != null;
}

/// Historical attribution retained for older gift-wallet records. These
/// wildlife clips are retired from the active video catalogue.
const pulseGiftCredits = <String, String>{
  'lion': 'Lions in the wild · Coverr · CC0 1.0\\nhttps://commons.wikimedia.org/wiki/File:Lions_in_the_wild.webm\\nhttps://creativecommons.org/publicdomain/zero/1.0/\\nTrimmed, resized and re-encoded for Pulse.',
  'royal_lions': 'Lions in the wild · Coverr · CC0 1.0\\nhttps://commons.wikimedia.org/wiki/File:Lions_in_the_wild.webm\\nhttps://creativecommons.org/publicdomain/zero/1.0/\\nDifferent excerpt, resized and re-encoded for Pulse.',
  'gorilla': 'Wild Western Lowland gorilla and his family foraging for figs · TheLeftCoast · CC BY 4.0\\nhttps://commons.wikimedia.org/wiki/File:Wild_Western_Lowland_gorilla_and_his_family_foraging_for_figs.webm\\nhttps://creativecommons.org/licenses/by/4.0/\\nTrimmed, resized and re-encoded for Pulse. No endorsement implied.',
  'thunder_falcon': 'Peregrine falcon in West Reno, Nevada, USA · Paul Hurtado · CC BY-SA 2.0\\nhttps://commons.wikimedia.org/wiki/File:Peregrine_falcon_(Falco_peregrinus)_in_West_Reno,_Nevada,_USA.webm\\nhttps://creativecommons.org/licenses/by-sa/2.0/\\nTrimmed, resized and re-encoded. This video excerpt and thumbnail remain CC BY-SA 2.0. No endorsement implied.',
};
