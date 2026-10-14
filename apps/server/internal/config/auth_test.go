package config

import (
	"strings"
	"testing"
	"time"
)

func TestAuthRequiresDatabaseAndPrivateSigningKey(t *testing.T) {
	cfg, err := Load("")
	if err != nil {
		t.Fatal(err)
	}
	cfg.Auth.Enabled = true
	if err := cfg.Validate(); err == nil {
		t.Fatal("启用认证但无数据库/密钥应失败")
	}
	cfg.Database.Enabled = true
	cfg.Database.DSN = "test:test@tcp(127.0.0.1:3306)/test"
	if err := cfg.Validate(); err == nil {
		t.Fatal("启用认证但未配置密钥应失败")
	}
	cfg.Auth.SigningKey = strings.Repeat("a", 48)
	if err := cfg.Validate(); err == nil {
		t.Fatal("低复杂度密钥应失败")
	}
	cfg.Auth.SigningKey = "bW9ybmluZy1vdHRlci1zaGlzaGktcHJpdmF0ZS1rZXktZW5vdWdo"
	if err := cfg.Validate(); err != nil {
		t.Fatal(err)
	}
	for _, bad := range []AuthConfig{
		{Enabled: true, SigningKey: cfg.Auth.SigningKey, Issuer: "", Audience: "taskloom", AccessTTL: time.Minute, RefreshTTL: time.Hour, BcryptCost: 12, MaxPasswordConcurrency: 4, RequestsPerMinute: 20},
		{Enabled: true, SigningKey: cfg.Auth.SigningKey, Issuer: "taskloom", Audience: "taskloom", AccessTTL: 0, RefreshTTL: time.Hour, BcryptCost: 12, MaxPasswordConcurrency: 4, RequestsPerMinute: 20},
	} {
		cfg.Auth = bad
		if cfg.Validate() == nil {
			t.Fatal("无效认证配置应失败")
		}
	}
}

func TestAuthEnvironmentOverridesAndRedaction(t *testing.T) {
	t.Setenv("TASKLOOM_AUTH_SIGNING_KEY", "never-print-this-private-key-123456789-ABCdef")
	t.Setenv("TASKLOOM_AUTH_ACCESS_TTL", "10m")
	cfg, err := Load("")
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Auth.AccessTTL != 10*time.Minute || cfg.Auth.SigningKey != "never-print-this-private-key-123456789-ABCdef" {
		t.Fatal("认证环境变量未生效")
	}
	if strings.Contains(cfg.SanitizedSummary()["auth_signing_key"].(string), "never-print") {
		t.Fatal("摘要泄露密钥")
	}
}
