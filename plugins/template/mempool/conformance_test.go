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

package mempool_test

import (
	"bytes"
	"context"
	"encoding/hex"
	"errors"
	"testing"

	"github.com/blinklabs-io/dingo-plugins/plugins/template/mempool"
	"github.com/blinklabs-io/dingo/sdk/chain"
)

// TestConformance checks the chain.Mempool contract as the sdk documents it.
// The sdk ships no mempool conformance suite yet; when it does, this test
// calls that suite instead.
func TestConformance(t *testing.T) {
	ctx := context.Background()
	hash := []byte{0xde, 0xad, 0xbe, 0xef}
	hexHash := hex.EncodeToString(hash)
	raw := []byte{0x84, 0xa0}

	t.Run("AddTx admits a byte payload", func(t *testing.T) {
		m := mempool.New()
		tx := chain.NewPayload(chain.TxView{Hash: hash}, raw)
		if err := m.AddTx(ctx, tx); err != nil {
			t.Fatalf("AddTx: %v", err)
		}
		got, ok := m.Get(hexHash)
		if !ok || !bytes.Equal(got, raw) {
			t.Fatalf("Get(%s) = %x, %v; want %x, true", hexHash, got, ok, raw)
		}
	})

	t.Run("AddTx encodes a native payload", func(t *testing.T) {
		m := mempool.New()
		tx := chain.NewNativePayload(
			chain.TxView{Hash: hash},
			struct{}{},
			func() ([]byte, error) { return raw, nil },
		)
		if err := m.AddTx(ctx, tx); err != nil {
			t.Fatalf("AddTx: %v", err)
		}
		if got, _ := m.Get(hexHash); !bytes.Equal(got, raw) {
			t.Fatalf("Get(%s) = %x; want %x", hexHash, got, raw)
		}
	})

	t.Run("AddTx refuses a payload with no encoding", func(t *testing.T) {
		m := mempool.New()
		tx := chain.NewNativePayload(chain.TxView{Hash: hash}, struct{}{}, nil)
		if err := m.AddTx(ctx, tx); !errors.Is(err, chain.ErrNoEncoding) {
			t.Fatalf("AddTx error = %v; want %v", err, chain.ErrNoEncoding)
		}
		if m.Len() != 0 {
			t.Fatalf("Len = %d after refused AddTx; want 0", m.Len())
		}
	})

	t.Run("AddTx refuses a payload with no hash", func(t *testing.T) {
		m := mempool.New()
		if err := m.AddTx(ctx, chain.NewPayload(chain.TxView{}, raw)); !errors.Is(err, mempool.ErrNoHash) {
			t.Fatalf("AddTx error = %v; want %v", err, mempool.ErrNoHash)
		}
	})

	t.Run("AddTx honors a cancelled context", func(t *testing.T) {
		m := mempool.New()
		cctx, cancel := context.WithCancel(ctx)
		cancel()
		if err := m.AddTx(cctx, chain.NewPayload(chain.TxView{Hash: hash}, raw)); !errors.Is(err, context.Canceled) {
			t.Fatalf("AddTx error = %v; want %v", err, context.Canceled)
		}
	})

	t.Run("Get returns a copy the caller cannot use to rewrite the pool", func(t *testing.T) {
		m := mempool.New()
		stored := []byte{0x01, 0x02}
		if err := m.AddTx(ctx, chain.NewPayload(chain.TxView{Hash: hash}, stored)); err != nil {
			t.Fatalf("AddTx: %v", err)
		}
		got, _ := m.Get(hexHash)
		got[0] = 0xff
		if again, _ := m.Get(hexHash); !bytes.Equal(again, []byte{0x01, 0x02}) {
			t.Fatalf("Get after writing to an earlier result = %x; want 0102", again)
		}
	})

	t.Run("RemoveTx removes by hexadecimal hash", func(t *testing.T) {
		m := mempool.New()
		if err := m.AddTx(ctx, chain.NewPayload(chain.TxView{Hash: hash}, raw)); err != nil {
			t.Fatalf("AddTx: %v", err)
		}
		m.RemoveTx(hexHash)
		if _, ok := m.Get(hexHash); ok {
			t.Fatalf("transaction %s still present after RemoveTx", hexHash)
		}
	})

	t.Run("RemoveTx of an absent hash is a no-op", func(t *testing.T) {
		m := mempool.New()
		m.RemoveTx(hexHash)
		if m.Len() != 0 {
			t.Fatalf("Len = %d; want 0", m.Len())
		}
	})
}
