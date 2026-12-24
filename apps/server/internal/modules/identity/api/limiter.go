package api

import (
	"sync"
	"time"
)

type bucket struct {
	expires time.Time
	count   int
}
type limiter struct {
	mu              sync.Mutex
	entries         map[string]bucket
	limit, capacity int
}

func newLimiter(limit, capacity int) *limiter {
	return &limiter{entries: make(map[string]bucket), limit: limit, capacity: capacity}
}
func (l *limiter) allow(key string, now time.Time) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	b, exists := l.entries[key]
	if !exists || !now.Before(b.expires) {
		if len(l.entries) >= l.capacity {
			for k, v := range l.entries {
				if !now.Before(v.expires) {
					delete(l.entries, k)
				}
			}
		}
		if _, ok := l.entries[key]; !ok && len(l.entries) >= l.capacity {
			// Evict the soonest-expiring bucket instead of failing closed across all users.
			var oldestKey string
			var oldestExp time.Time
			first := true
			for k, v := range l.entries {
				if first || v.expires.Before(oldestExp) {
					oldestKey = k
					oldestExp = v.expires
					first = false
				}
			}
			if !first {
				delete(l.entries, oldestKey)
			}
		}
		b = bucket{expires: now.Add(time.Minute)}
	}
	if b.count >= l.limit {
		return false
	}
	b.count++
	l.entries[key] = b
	return true
}
