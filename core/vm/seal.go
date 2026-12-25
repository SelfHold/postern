package vm

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"encoding/base64"
	"errors"
)

// A VM's disk passphrase is kept sealed with Shard's app key (AES-256-GCM),
// so vms.json never holds it readable: without Shard, unlocked, it cannot
// be opened.

// sealLabel binds a sealed value to its use.
var sealLabel = []byte("postern vm disk passphrase v1")

func gcm(key []byte) (cipher.AEAD, error) {
	if len(key) != 32 {
		return nil, errors.New("the key must be 32 bytes")
	}
	b, err := aes.NewCipher(key)
	if err != nil {
		return nil, err
	}
	return cipher.NewGCM(b)
}

// seal encrypts plain with key: base64 of nonce and ciphertext.
func seal(key, plain []byte) (string, error) {
	g, err := gcm(key)
	if err != nil {
		return "", err
	}
	nonce := make([]byte, g.NonceSize())
	if _, err := rand.Read(nonce); err != nil {
		return "", err
	}
	return base64.StdEncoding.EncodeToString(g.Seal(nonce, nonce, plain, sealLabel)), nil
}

// unseal reverses seal.
func unseal(key []byte, sealed string) ([]byte, error) {
	g, err := gcm(key)
	if err != nil {
		return nil, err
	}
	data, err := base64.StdEncoding.DecodeString(sealed)
	if err != nil || len(data) < g.NonceSize() {
		return nil, errors.New("the sealed passphrase is damaged")
	}
	plain, err := g.Open(nil, data[:g.NonceSize()], data[g.NonceSize():], sealLabel)
	if err != nil {
		return nil, errors.New("the passphrase was sealed with another Shard key")
	}
	return plain, nil
}
