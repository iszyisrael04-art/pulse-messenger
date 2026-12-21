import 'legendary_catalog.dart';

/// Exactly thirteen LIVE gifts use video: nine Legendary and four Premium.
/// Every other gift is displayed as its still artwork; retired wildlife clips
/// are not part of the active video catalogue.
bool pulseGiftHasVideo(Map event) {
  if (event['notification_only'] == true) return false;
  return pulseLegendaryForEvent(event) != null;
}
