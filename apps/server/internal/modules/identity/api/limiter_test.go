package api

import (
	"testing"
	"time"
)

func TestLimiterBoundsRequestsAndKeys(t *testing.T) {
	now := time.Date(2026, 10, 10, 0, 0, 0, 0, time.UTC)
	limiter := newLimiter(2, 2)
	if !limiter.allow("a", now) || !limiter.allow("a", now) || limiter.allow("a", now) {
		t.Fatal("同IP超过窗口限额必须拒绝")
	}
	if !limiter.allow("b", now.Add(time.Second)) {
		t.Fatal("容量内新键应放行")
	}
	if !limiter.allow("c", now.Add(2*time.Second)) {
		t.Fatal("容量满时应淘汰最老窗口而不是全局阻断新用户")
	}
	if len(limiter.entries) > 2 {
		t.Fatalf("槽位总数超过容量上限: %d", len(limiter.entries))
	}
	if !limiter.allow("d", now.Add(2*time.Minute)) {
		t.Fatal("过期窗口应释放容量")
	}
}
