// Accessibility settings from the macOS 26 SDK header. Darling has no accessibility preferences pane,
// so every preference reads as off.
#include <stdbool.h>

bool AXPrefersNonBlinkingTextInsertionIndicator(void) {
	return false;
}
