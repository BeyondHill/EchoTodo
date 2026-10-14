package database

import (
	"github.com/go-sql-driver/mysql"
	"testing"
)

func TestNormalizeMySQLDSNQuotesSQLSessionTimeZone(t *testing.T) {
	normalized, err := NormalizeMySQLDSN("test:test@tcp(127.0.0.1:3306)/test")
	if err != nil {
		t.Fatal(err)
	}
	parsed, err := mysql.ParseDSN(normalized)
	if err != nil {
		t.Fatal(err)
	}
	if parsed.Params["time_zone"] != "'+00:00'" {
		t.Fatalf("MySQL session SET needs quoted SQL time zone, got %q", parsed.Params["time_zone"])
	}
}

func TestNormalizeMySQLDSNUsesChangedRowsForInitialization(t *testing.T) {
	normalized, err := NormalizeMySQLDSN("test:test@tcp(127.0.0.1:3306)/test?clientFoundRows=true")
	if err != nil {
		t.Fatal(err)
	}
	parsed, err := mysql.ParseDSN(normalized)
	if err != nil {
		t.Fatal(err)
	}
	if parsed.ClientFoundRows {
		t.Fatal("unchanged settings must report 0 affected rows, not masquerade as new initialization")
	}
}
