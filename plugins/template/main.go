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

// Command dingo-plugin-template is the starting point for a new Dingo plugin.
// Copy plugins/template, rename it, and replace the mempool package with the
// role the plugin provides.
package main

import (
	"flag"
	"fmt"
	"os"

	"github.com/blinklabs-io/dingo-plugins/plugins/template/mempool"
)

// version is set at release time with -ldflags "-X main.version=...".
var version = "devel"

func main() {
	showVersion := flag.Bool("version", false, "print the version and exit")
	flag.Parse()
	if *showVersion {
		fmt.Println(version)
		return
	}
	_ = mempool.New()
	// The sdk this plugin builds against defines the role contracts but not
	// yet the host protocol that launches and serves a plugin process, so
	// there is nothing to serve the role over.
	fmt.Fprintln(os.Stderr, "dingo-plugin-template: the sdk defines no plugin host protocol yet")
	os.Exit(2)
}
