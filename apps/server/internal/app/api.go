package app

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"time"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/config"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/hall"
	hallapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/hall/api"
	hallrepo "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/hall/mysqlrepo"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity"
	identityapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity/api"
	identityrepo "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity/mysqlrepo"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/journal"
	journalapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/journal/api"
	journalrepo "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/journal/mysqlrepo"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/team"
	teamapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/team/api"
	teamrepo "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/team/mysqlrepo"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
	workspaceapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace/api"
	workspacerepo "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace/mysqlrepo"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/platform/database"
	platformmetrics "github.com/BeyondHill/EchoTodo/apps/server/internal/platform/metrics"
	redisclient "github.com/BeyondHill/EchoTodo/apps/server/internal/platform/redis"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/platform/token"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi"
)

type API struct {
	server          *http.Server
	logger          *slog.Logger
	shutdownTimeout time.Duration
	database        *database.DB
	redis           *redisclient.Client
}

func NewAPI(cfg config.Config, logger *slog.Logger) (*API, error) {
	if err := cfg.Auth.Validate(cfg.Database.Enabled); err != nil {
		return nil, err
	}
	var db *database.DB
	var redis *redisclient.Client
	var metrics *platformmetrics.Metrics
	var checks []httpapi.ReadyCheck

	if cfg.Database.Enabled {
		openCtx, cancel := context.WithTimeout(context.Background(), cfg.Database.PingTimeout)
		defer cancel()

		opened, err := database.Open(openCtx, cfg.Database)
		if err != nil {
			return nil, err
		}
		db = opened
		checks = append(checks, httpapi.ReadyCheck{
			Name: "mysql",
			Check: func(ctx context.Context) error {
				pingCtx, cancel := context.WithTimeout(ctx, cfg.Database.PingTimeout)
				defer cancel()
				return db.Ping(pingCtx)
			},
		})
	}

	if cfg.Redis.Enabled {
		openCtx, cancel := context.WithTimeout(context.Background(), cfg.Redis.PingTimeout)
		defer cancel()

		opened, err := redisclient.Open(openCtx, cfg.Redis)
		if err != nil {
			if db != nil {
				_ = db.Close()
			}
			return nil, err
		}
		redis = opened
		checks = append(checks, httpapi.ReadyCheck{
			Name: "redis",
			Check: func(ctx context.Context) error {
				pingCtx, cancel := context.WithTimeout(ctx, cfg.Redis.PingTimeout)
				defer cancel()
				return redis.Ping(pingCtx)
			},
		})
	}

	if cfg.Observability.Metrics.Enabled {
		created, err := platformmetrics.New(cfg.Observability.Metrics)
		if err != nil {
			if db != nil {
				_ = db.Close()
			}
			if redis != nil {
				_ = redis.Close()
			}
			return nil, err
		}
		metrics = created
	}

	var identityHandler *identityapi.Handler
	var workspaceHandler *workspaceapi.Handler
	var teamHandler *teamapi.Handler
	var hallHandler *hallapi.Handler
	var journalHandler *journalapi.Handler
	if cfg.Auth.Enabled {
		tokens, err := token.New([]byte(cfg.Auth.SigningKey), cfg.Auth.Issuer, cfg.Auth.Audience)
		if err != nil {
			_ = db.Close()
			if redis != nil {
				_ = redis.Close()
			}
			return nil, err
		}
		service, err := identity.NewService(identityrepo.New(db.SQL), identityrepo.NewSessions(db.SQL), tokens, identity.Options{AccessTTL: cfg.Auth.AccessTTL, RefreshTTL: cfg.Auth.RefreshTTL, BcryptCost: cfg.Auth.BcryptCost, MaxConcurrentPasswords: cfg.Auth.MaxPasswordConcurrency})
		if err != nil {
			_ = db.Close()
			if redis != nil {
				_ = redis.Close()
			}
			return nil, err
		}
		identityHandler = identityapi.NewHandler(service, cfg.Auth.RequestsPerMinute)
		records := workspacerepo.NewRecords(db.SQL)
		migrationCtx, cancelMigration := context.WithTimeout(context.Background(), 2*time.Minute)
		migrationErr := records.MigrateLegacy(migrationCtx)
		cancelMigration()
		if migrationErr != nil {
			_ = db.Close()
			if redis != nil {
				_ = redis.Close()
			}
			return nil, fmt.Errorf("migrate relational workspaces: %w", migrationErr)
		}
		workspaceHandler = workspaceapi.NewHandler(workspace.NewService(records))
		teamHandler = teamapi.NewHandler(team.NewService(teamrepo.New(db.SQL)))
		hallHandler = hallapi.NewHandler(hall.NewService(hallrepo.New(db.SQL)))
		journalHandler = journalapi.NewHandler(journal.NewService(journalrepo.New(db.SQL)))
	}
	router, err := httpapi.NewRouter(httpapi.RouterOptions{
		Identity:        identityHandler,
		Workspace:       workspaceHandler,
		Team:            teamHandler,
		Hall:            hallHandler,
		Journal:         journalHandler,
		App:             cfg.App,
		HTTP:            cfg.HTTP,
		Logger:          logger,
		ReadyTimeout:    readinessTimeout(cfg),
		ReadinessChecks: checks,
		Metrics:         metrics,
	})
	if err != nil {
		if db != nil {
			_ = db.Close()
		}
		if redis != nil {
			_ = redis.Close()
		}
		return nil, err
	}

	server := &http.Server{
		Addr:              cfg.HTTP.Addr,
		Handler:           router,
		ReadHeaderTimeout: cfg.HTTP.ReadHeaderTimeout,
		ReadTimeout:       cfg.HTTP.ReadTimeout,
		WriteTimeout:      cfg.HTTP.WriteTimeout,
		IdleTimeout:       cfg.HTTP.IdleTimeout,
		MaxHeaderBytes:    cfg.HTTP.MaxHeaderBytes,
	}

	return &API{
		server:          server,
		logger:          logger,
		shutdownTimeout: cfg.HTTP.ShutdownTimeout,
		database:        db,
		redis:           redis,
	}, nil
}

func (a *API) Run(ctx context.Context) (err error) {
	defer func() {
		if closeErr := a.close(); closeErr != nil {
			if err != nil {
				err = errors.Join(err, closeErr)
				return
			}
			err = closeErr
		}
	}()

	errCh := make(chan error, 1)
	go func() {
		a.logger.Info("api listening", "addr", a.server.Addr)
		if err := a.server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
			return
		}
		errCh <- nil
	}()

	select {
	case err := <-errCh:
		return err
	case <-ctx.Done():
	}

	shutdownCtx, cancel := context.WithTimeout(context.Background(), a.shutdownTimeout)
	defer cancel()

	a.logger.Info("api shutting down", "timeout", a.shutdownTimeout.String())
	if err := a.server.Shutdown(shutdownCtx); err != nil {
		return fmt.Errorf("shutdown api: %w", err)
	}
	return <-errCh
}

func (a *API) close() error {
	var err error
	if a.database != nil {
		if closeErr := a.database.Close(); closeErr != nil {
			err = errors.Join(err, fmt.Errorf("close mysql: %w", closeErr))
		}
	}
	if a.redis != nil {
		if closeErr := a.redis.Close(); closeErr != nil {
			err = errors.Join(err, fmt.Errorf("close redis: %w", closeErr))
		}
	}
	return err
}

func readinessTimeout(cfg config.Config) time.Duration {
	timeout := 2 * time.Second
	if cfg.Database.Enabled && cfg.Database.PingTimeout > timeout {
		timeout = cfg.Database.PingTimeout
	}
	if cfg.Redis.Enabled && cfg.Redis.PingTimeout > timeout {
		timeout = cfg.Redis.PingTimeout
	}
	return timeout
}
