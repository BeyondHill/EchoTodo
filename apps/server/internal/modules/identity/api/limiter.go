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
			return false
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
