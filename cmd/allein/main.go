// Allein's server components. They are one program, and each component starts it
// in a different role.
//
// So far the roles only answer health checks.
package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"
)

var version = "dev" // set by the build

var roles = map[string]func(context.Context) error{
	// Components, which run until they are stopped.
	"api":           serve,
	"file-gateway":  serve,
	"worker":        serve,
	"provisioner":   serve,
	"model-gateway": serve,
	// Jobs, which run once during installation.
	"migrate":       migrate,
	"check-sandbox": checkSandbox,
}

func main() {
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout, nil)))
	if len(os.Args) != 2 || roles[os.Args[1]] == nil {
		fmt.Fprintln(os.Stderr, "usage: allein api|file-gateway|worker|provisioner|model-gateway|migrate|check-sandbox")
		os.Exit(2)
	}
	role := os.Args[1]
	slog.SetDefault(slog.With("role", role, "version", version))

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	if err := roles[role](ctx); err != nil {
		slog.Error("stopped", "error", err)
		os.Exit(1)
	}
}

func serve(ctx context.Context) error {
	mux := http.NewServeMux()
	// Two addresses, because a failed liveness check restarts the pod. Only
	// readiness may depend on the database and other services.
	mux.HandleFunc("GET /livez", func(http.ResponseWriter, *http.Request) {})
	mux.HandleFunc("GET /readyz", func(http.ResponseWriter, *http.Request) {})
	server := &http.Server{Addr: ":8080", Handler: mux, ReadHeaderTimeout: 10 * time.Second}
	go func() {
		<-ctx.Done()
		_ = server.Shutdown(context.Background())
	}()
	slog.Info("started")
	if err := server.ListenAndServe(); !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
}

func migrate(context.Context) error {
	slog.Info("there are no migrations yet")
	return nil
}

// checkSandbox runs in the sandbox namespace, with the RuntimeClass of a sandbox.
func checkSandbox(context.Context) error {
	kernel, err := os.ReadFile("/proc/version")
	if err != nil {
		return err
	}
	if !strings.Contains(strings.ToLower(string(kernel)), "gvisor") {
		return errors.New("this pod does not run on gVisor; check the RuntimeClass")
	}
	slog.Info("gVisor works")
	return nil
}
