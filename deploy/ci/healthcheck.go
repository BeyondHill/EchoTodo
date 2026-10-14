package main
import ("encoding/json"; "net/http"; "os"; "time")
func main() {
    c := &http.Client{Timeout: 3 * time.Second}
    r, err := c.Get("http://127.0.0.1:8080/ready")
    if err != nil { os.Exit(1) }
    defer r.Body.Close()
    var result struct { Code int; Data struct { Status string } }
    if r.StatusCode != 200 || json.NewDecoder(r.Body).Decode(&result) != nil || result.Code != 0 || result.Data.Status != "ready" { os.Exit(1) }
}
