// Shared by film_map.frag and film.frag (inlined by build.sh).
float lum(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

// How much grey film (alpha) a background of luminance L gets. Below
// `knee` none; above it the result is eased toward `target` (never
// brighter), and the film is the alpha that gets there with `greyLum`.
float filmAlpha(float L, float knee, float target, float maxFilm, float greyLum) {
    if (L <= knee) return 0.0;
    float span = max(target - knee, 1e-3);
    float o = knee + span * (1.0 - exp(-(L - knee) / span));
    return clamp((L - o) / max(L - greyLum, 1e-3), 0.0, maxFilm);
}
