package net

import "net/http"

// WithCrossOriginIsolation sets COOP/COEP on every response so the Godot Web
// build can use SharedArrayBuffer (crossOriginIsolated). Wrap only the web
// static FileServer — do not apply to /ws, /healthz, /admin, or catalog.
func WithCrossOriginIsolation(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cross-Origin-Opener-Policy", "same-origin")
		w.Header().Set("Cross-Origin-Embedder-Policy", "require-corp")
		next.ServeHTTP(w, r)
	})
}
