// Copyright 2026 Blink Labs Software
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Package mempool is the template plugin's role implementation: an in-memory
// chain.Mempool. It is the part a new plugin replaces with its own role.
package mempool

import (
	"context"
	"encoding/hex"
	"errors"
	"slices"
	"sync"

	"github.com/blinklabs-io/dingo/sdk/chain"
)

// ErrNoHash is returned by AddTx for a transaction whose view carries no hash,
// since RemoveTx could never find it again.
var ErrNoHash = errors.New("mempool: transaction has no hash")

// Mempool holds admitted transactions by hash. The zero value is not usable;
// call New.
type Mempool struct {
	mu  sync.Mutex
	txs map[string][]byte
}

var _ chain.Mempool = (*Mempool)(nil)

// New returns an empty Mempool.
func New() *Mempool {
	return &Mempool{txs: make(map[string][]byte)}
}

// AddTx implements chain.Mempool. It stores the transaction's encoded bytes,
// so a payload without an encoding is refused with chain.ErrNoEncoding. A
// transaction already present is replaced.
func (m *Mempool) AddTx(ctx context.Context, tx chain.Tx) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	hash := tx.View().Hash
	if len(hash) == 0 {
		return ErrNoHash
	}
	raw, err := tx.Bytes()
	if err != nil {
		return err
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	m.txs[hex.EncodeToString(hash)] = raw
	return nil
}

// RemoveTx implements chain.Mempool. Removing an absent transaction is a
// no-op.
func (m *Mempool) RemoveTx(txHash string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	delete(m.txs, txHash)
}

// Get returns a copy of the encoded transaction with the given hexadecimal
// hash, so the caller may modify it without changing the pool.
func (m *Mempool) Get(txHash string) ([]byte, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	raw, ok := m.txs[txHash]
	return slices.Clone(raw), ok
}

// Len returns the number of transactions held.
func (m *Mempool) Len() int {
	m.mu.Lock()
	defer m.mu.Unlock()
	return len(m.txs)
}
