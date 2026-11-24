# Notification observer removal during deallocation

Selector registrations keep an immutable, unretained observer identity for
removal. The identity is compared but never dereferenced. Notification delivery
still promotes the zeroing weak reference before sending a message.

Previously, removal tried to promote every matching weak observer. An observer
removing itself during deallocation cannot be retained, so its registration
was left behind. Promoting unrelated observers also introduces unnecessary
retain/release work during teardown. Explicit removal now matches the stored
identity without touching the recipient's lifetime. Block-token removal and
name/object filters remain in place; nil removal retains its previous behavior.

The extended `NotificationObserverLifetime.m` control reproduces the old
failure on its first deallocation. The candidate passes 256 self-removals with
no remaining registration metadata, plus the existing weak lifetime, reentrant
removal, filtering, promoted delivery and block-token controls. Registration
count inspection is confined to the owned implementation test; it does not
pretend Apple's SDK exposes that private storage.

Word's sampled hot main thread was in notification removal during launch-time
autorelease-pool drainage. These controls establish the removal defect and its
correction. Word's CPU usage and input must still be verified with the rebuilt
Foundation provider.
