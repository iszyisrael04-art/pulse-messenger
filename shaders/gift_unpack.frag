#version 460 core
#include <flutter/runtime_effect.glsl>
// ImageFilter supplies the size and rendered packed-video texture.
uniform vec2 u_size;
uniform sampler2D u_texture;
out vec4 fragColor;
void main() {
  vec2 uv = FlutterFragCoord().xy / u_size;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  // The left half contains the uploaded gift video.
  if (uv.x >= 0.5) { fragColor = vec4(0.0); return; }
  vec3 rgb = texture(u_texture, uv).rgb;
  // Show the uploaded gift clip at full opacity so the complete footage stays clear.
  fragColor = vec4(rgb, 1.0);
}
