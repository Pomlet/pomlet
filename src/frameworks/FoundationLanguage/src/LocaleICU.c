#include "LocaleICU.h"
// ICU public uloc.h API: UErrorCode has signed 32-bit enum ABI.
// U_BUFFER_OVERFLOW_ERROR (15) returns the required capacity for retry.
extern int32_t uloc_addLikelySubtags(const char *, char *, int32_t, int32_t *);
int32_t oriel_locale_maximal_identifier(const char *identifier, char *output, int32_t capacity) {
    int32_t status = 0;
    int32_t length = uloc_addLikelySubtags(identifier, output, capacity, &status);
    return status <= 0 || status == 15 ? length : -1;
}
extern int32_t uloc_getLanguage(const char *, char *, int32_t, int32_t *);
extern int32_t uloc_getCharacterOrientation(const char *, int32_t *);
int32_t oriel_locale_language_code(const char *identifier, char *output, int32_t capacity) {
    int32_t status = 0;
    int32_t length = uloc_getLanguage(identifier, output, capacity, &status);
    return status <= 0 || status == 15 ? length : -1;
}
int32_t oriel_locale_character_direction(const char *identifier) {
    int32_t status = 0;
    int32_t direction = uloc_getCharacterOrientation(identifier, &status);
    return status <= 0 && direction >= 0 && direction <= 3 ? direction + 1 : 0;
}
#include <string.h>
#include <stdio.h>
extern int32_t uloc_getScript(const char *, char *, int32_t, int32_t *);
extern int32_t uloc_getCountry(const char *, char *, int32_t, int32_t *);
int32_t oriel_locale_components_identifier(const char *identifier, char *output, int32_t capacity) {
    // Locale.Language represents only language/script/region, not variants or keywords.
    char language[157], script[157], country[157];
    int32_t status = 0;
    int32_t length = uloc_getLanguage(identifier, language, sizeof(language), &status);
    if (status > 0 || length >= sizeof(language))
        return -1;
    length = uloc_getScript(identifier, script, sizeof(script), &status);
    if (status > 0 || length >= sizeof(script))
        return -1;
    length = uloc_getCountry(identifier, country, sizeof(country), &status);
    if (status > 0 || length >= sizeof(country))
        return -1;
    return snprintf(output, capacity, "%s%s%s%s%s", language,
        script[0] ? "_" : "", script, country[0] ? "_" : "", country);
}
