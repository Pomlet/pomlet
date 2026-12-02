# Keychain key broker

Oriel. macOS keeps the keys of data-protection keychain items
wrapped by the AppleKeyStore. In Oriel, Darling's `libaks` sends those wrap and
unwrap requests to this helper. The helper holds the key-encryption keys, so
they never enter the Darling prefix. Apps such as Word store their sign-in
tokens in that keychain.

Each keybag has one random 32-byte secret. The helper derives a key per key
class from it with HKDF-SHA256 and wraps keys with RFC 3394 AES key wrap. The
secret is stored in the Secret Service (GNOME Keyring, KWallet) under the
`org.darlinghq.Oriel.Keybag` schema. If no Secret Service answers when the
keybag is first used, the secret goes into a mode-0600 file in the state
directory instead. A keybag stays with the backend where it was created: if a
keyring that holds the secret is later locked or missing, the keychain reads as
locked. The helper does not create a second secret in that case.

```
oriel-keystore --keybag ID --state-directory DIR --socket PATH   # serve; prints ORIEL_KEYSTORE_READY
oriel-keystore --keybag ID --state-directory DIR --backend       # secret-service, file or none
oriel-keystore --keybag ID --state-directory DIR --forget        # delete the secret
```

`oriel run` starts the helper with the prefix volume as the keybag. Its socket
is `/private/var/run/oriel/keystore.sock` inside the prefix. Only clients with
the helper's UID are served. The `protocol` crate describes the frames.
`oriel uninstall --purge` forgets the secret, and `oriel doctor` shows which
backend holds it.

Protection: keychain items copied out of the prefix or from a backup cannot be
read without the secret. Another process running as the same user can still
ask the Secret Service, or this helper, for it.
