# Keychain key broker

Pomlet. macOS keeps the keys of data-protection keychain items
wrapped by the AppleKeyStore. In Pomlet, Darling's `libaks` sends those wrap and
unwrap requests to this helper. The helper holds the key-encryption keys, so
they never enter the Darling prefix. Applications store their sign-in
tokens in that keychain.

Each keybag has one random 32-byte secret. The helper derives a key per key
class from it with HKDF-SHA256 and wraps keys with RFC 3394 AES key wrap. The
secret is stored in the Secret Service (GNOME Keyring, KWallet) under the
`org.darlinghq.Oriel.Keybag` schema; it keeps the project's former name so
stored keys are still found. If no Secret Service answers when the keybag is
first used, the secret goes into a mode-0600 file in the state
directory instead. A keybag stays with the backend where it was created: if a
keyring that holds the secret is later locked or missing, the keychain reads as
locked. The helper does not create a second secret in that case.

```
pomlet-keystore --keybag ID --state-directory DIR --socket PATH   # serve; prints POMLET_KEYSTORE_READY
pomlet-keystore --keybag ID --state-directory DIR --backend       # secret-service, file or none
pomlet-keystore --keybag ID --state-directory DIR --forget        # delete the secret
```

`pomlet run` starts the helper with the prefix volume as the keybag. Its socket
is `/private/var/run/pomlet/keystore.sock` inside the prefix. Only clients with
the helper's UID are served. The `protocol` crate describes the frames.
`pomlet uninstall --purge` forgets the secret, and `pomlet doctor` shows which
backend holds it.

Protection: keychain items copied out of the prefix or from a backup cannot be
read without the secret. Another process running as the same user can still
ask the Secret Service, or this helper, for it.
