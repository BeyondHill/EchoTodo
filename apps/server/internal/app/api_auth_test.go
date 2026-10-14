package app

import (
	"io"
	"log/slog"
	"github.com/BeyondHill/Taskloom/apps/server/internal/config"
	"testing"
)

func TestNewAPIRejectsAuthenticationWithoutDatabase(t *testing.T) {
	cfg, err := config.Load("")
	if err != nil {
		t.Fatal(err)
	}
	cfg.Auth.Enabled = true
	api, err := NewAPI(cfg, slog.New(slog.NewTextHandler(io.Discard, nil)))
	if api != nil {
		_ = api.close()
	}
	if err == nil {
		t.Fatal("认证不能无持久化数据库启动")
	}
}
