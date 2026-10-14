package api

import (
	"encoding/json"
	"testing"
)

func TestSaveRequestRejectsMissingNullAndUnknownFields(t *testing.T) {
	valid := `{"expectedServerRevision":0,"workspace":{"schemaVersion":1,"projects":[],"tasks":[],"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}}}`
	var dto SaveRequest
	if err := json.Unmarshal([]byte(valid), &dto); err != nil {
		t.Fatal(err)
	}
	if d := dto.Validate(); len(d) != 0 {
		t.Fatal(d)
	}
	for _, body := range []string{
		`{"expectedServerRevision":null,"workspace":{"schemaVersion":1,"projects":[],"tasks":[],"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}}}`,
		`{"expectedServerRevision":0,"workspace":{"schemaVersion":1,"projects":[],"tasks":[],"settings":{"dailyEntertainmentMinutes":90}}}`,
		`{"expectedServerRevision":0,"workspace":{"schemaVersion":1,"projects":null,"tasks":[],"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}}}`,
		`{"expectedServerRevision":0,"workspace":{"schemaVersion":1,"projects":[],"tasks":[],"revision":3,"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}}}`,
		`{"expectedServerRevision":0,"workspace":{"schemaVersion":1,"projects":[],"tasks":[{"id":"t","title":"事","description":"","nextStep":"","kind":"task","status":"todo","important":null,"urgent":false,"category":"work"}],"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}}}`,
	} {
		var bad SaveRequest
		if err := json.Unmarshal([]byte(body), &bad); err == nil && len(bad.Validate()) == 0 {
			t.Fatalf("accepted %s", body)
		}
	}
}
