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
	if !limiter.allow("b", now) || limiter.allow("c", now) {
		t.Fatal("新IP不能绕过容量限制")
	}
	if !limiter.allow("c", now.Add(time.Minute)) {
		t.Fatal("过期窗口应释放容量")
	}
}
