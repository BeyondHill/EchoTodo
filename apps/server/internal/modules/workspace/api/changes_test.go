package api

import (
	"encoding/json"
	"testing"
)

func TestChangesRequestRequiresExplicitVersionAndNullableValue(t *testing.T) {
	for _, body := range []string{
		`{"projects":[],"tasks":[]}`,
		`{"projects":[],"tasks":[{"id":"t","expectedVersion":1,"value":null}]}`,
	} {
		var dto ChangesRequest
		if err := json.Unmarshal([]byte(body), &dto); err != nil || len(dto.Validate()) != 0 {
			t.Fatalf("valid body %s: %v %v", body, err, dto.Validate())
		}
	}
	for _, body := range []string{
		`{"projects":[],"tasks":[{"id":"t","value":null}]}`,
		`{"projects":[],"tasks":[{"id":"t","expectedVersion":0}]}`,
		`{"projects":null,"tasks":[]}`,
		`{"projects":[],"tasks":[],"settings":null}`,
		`{"projects":[],"tasks":[],"settings":{"expectedVersion":0,"value":{"dailyEntertainmentMinutes":90}}}`,
		`{"projects":[],"tasks":[{"id":"t","expectedVersion":0,"value":{"id":"t","title":"a","description":"","nextStep":"","kind":"task","status":"todo","urgent":false,"category":"work"}}]}`,
		`{"projects":[],"tasks":[],"unknown":true}`,
	} {
		var dto ChangesRequest
		if err := json.Unmarshal([]byte(body), &dto); err == nil && len(dto.Validate()) == 0 {
			t.Fatalf("accepted %s", body)
		}
	}
}
