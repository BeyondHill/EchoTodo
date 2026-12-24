package api

import (
	"context"
	"errors"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/request"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/response"
)

type Service interface {
	Register(context.Context, identity.RegisterInput) (identity.User, error)
	Login(context.Context, string, string) (identity.TokenPair, error)
	Refresh(context.Context, string) (identity.TokenPair, error)
	Authenticate(context.Context, string) (identity.Principal, error)
	Logout(context.Context, identity.Principal) error
}

type profileService interface {
	UpdateNickname(context.Context, uint64, string) (identity.User, error)
	ChangePassword(context.Context, uint64, string, string) error
}
type Handler struct {
	service               Service
	ipLimit, accountLimit *limiter
}

func NewHandler(service Service, requestsPerMinute int) *Handler {
	return &Handler{service: service, ipLimit: newLimiter(requestsPerMinute, 4096), accountLimit: newLimiter(requestsPerMinute, 4096)}
}

func (h *Handler) RegisterRoutes(group *gin.RouterGroup) {
	auth := group.Group("/auth")
	auth.Use(func(c *gin.Context) {
		if !h.ipLimit.allow(c.ClientIP(), time.Now()) {
			rateLimited(c)
			return
		}
		c.Next()
	})
	auth.POST("/register", h.register)
	auth.POST("/login", h.login)
	auth.POST("/refresh", h.refresh)
	group.POST("/auth/logout", h.RequireIdentity(), h.logout)
	group.GET("/users/me", h.RequireIdentity(), func(c *gin.Context) { p, _ := CurrentPrincipal(c); response.OK(c, publicUser(p.User)) })
	group.PATCH("/users/me", h.RequireIdentity(), h.updateProfile)
	group.POST("/users/me/password", h.RequireIdentity(), h.changePassword)
}

const principalKey = "echotodo.auth.principal"

func CurrentPrincipal(c *gin.Context) (identity.Principal, bool) {
	p, ok := c.Get(principalKey)
	if !ok {
		return identity.Principal{}, false
	}
	v, ok := p.(identity.Principal)
	return v, ok
}

func (h *Handler) RequireIdentity() gin.HandlerFunc {
	return func(c *gin.Context) {
		parts := strings.Fields(c.GetHeader("Authorization"))
		if len(parts) != 2 || !strings.EqualFold(parts[0], "Bearer") || len(parts[1]) > 4096 {
			response.Error(c, response.Unauthorized())
			return
		}
		p, err := h.service.Authenticate(c.Request.Context(), parts[1])
		if err != nil {
			writeError(c, err)
			return
		}
		c.Set(principalKey, p)
		c.Next()
	}
}

func (h *Handler) OptionalIdentity() gin.HandlerFunc {
	return func(c *gin.Context) {
		parts := strings.Fields(c.GetHeader("Authorization"))
		if len(parts) == 2 && strings.EqualFold(parts[0], "Bearer") && len(parts[1]) <= 4096 {
			if p, err := h.service.Authenticate(c.Request.Context(), parts[1]); err == nil {
				c.Set(principalKey, p)
			}
		}
		c.Next()
	}
}

type registerRequest struct {
	Username *string `json:"username"`
	Password *string `json:"password"`
	Nickname *string `json:"nickname"`
}

func (r registerRequest) Validate() []response.ValidationDetail {
	d := requiredText(r.Username, "username", 64)
	d = append(d, requiredText(r.Password, "password", 72)...)
	if r.Nickname != nil && len(*r.Nickname) > 256 {
		d = append(d, response.ValidationDetail{Field: "nickname", Reason: "length"})
	}
	return d
}

type loginRequest struct {
	Username *string `json:"username"`
	Password *string `json:"password"`
}

var usernameFormat = regexp.MustCompile(`^[A-Za-z0-9_][A-Za-z0-9_.-]{2,63}$`)

func (r loginRequest) Validate() []response.ValidationDetail {
	details := append(requiredText(r.Username, "username", 64), requiredText(r.Password, "password", 72)...)
	if r.Username != nil && !usernameFormat.MatchString(*r.Username) {
		details = append(details, response.ValidationDetail{Field: "username", Reason: "format"})
	}
	return details
}

type refreshRequest struct {
	RefreshToken *string `json:"refreshToken"`
}

func (r refreshRequest) Validate() []response.ValidationDetail {
	return requiredText(r.RefreshToken, "refreshToken", 128)
}
func requiredText(v *string, field string, max int) []response.ValidationDetail {
	if v == nil || len(*v) == 0 {
		return []response.ValidationDetail{{Field: field, Reason: "required"}}
	}
	if len(*v) > max {
		return []response.ValidationDetail{{Field: field, Reason: "length"}}
	}
	return nil
}

type userDTO struct {
	ID        string `json:"id"`
	Username  string `json:"username"`
	Nickname  string `json:"nickname"`
	Avatar    string `json:"avatar"`
	Status    string `json:"status"`
	CreatedAt string `json:"createdAt"`
	UpdatedAt string `json:"updatedAt"`
}

func publicUser(u identity.User) userDTO {
	return userDTO{ID: strconv.FormatUint(u.ID, 10), Username: u.Username, Nickname: u.Nickname, Avatar: u.Avatar, Status: string(u.Status), CreatedAt: u.CreatedAt.UTC().Format(time.RFC3339Nano), UpdatedAt: u.UpdatedAt.UTC().Format(time.RFC3339Nano)}
}

type tokensDTO struct {
	AccessToken      string `json:"accessToken"`
	RefreshToken     string `json:"refreshToken"`
	TokenType        string `json:"tokenType"`
	AccessExpiresAt  string `json:"accessExpiresAt"`
	RefreshExpiresAt string `json:"refreshExpiresAt"`
}

func publicTokens(t identity.TokenPair) tokensDTO {
	return tokensDTO{AccessToken: t.AccessToken, RefreshToken: t.RefreshToken, TokenType: "Bearer", AccessExpiresAt: t.AccessExpiresAt.UTC().Format(time.RFC3339Nano), RefreshExpiresAt: t.RefreshExpiresAt.UTC().Format(time.RFC3339Nano)}
}

func (h *Handler) register(c *gin.Context) {
	var dto registerRequest
	if err := request.BindJSON(c, &dto); err != nil {
		response.Error(c, err)
		return
	}
	nickname := ""
	if dto.Nickname != nil {
		nickname = *dto.Nickname
	}
	u, err := h.service.Register(c.Request.Context(), identity.RegisterInput{Username: *dto.Username, Password: *dto.Password, Nickname: nickname})
	if err != nil {
		writeError(c, err)
		return
	}
	response.Created(c, "", publicUser(u))
}
func (h *Handler) login(c *gin.Context) {
	var dto loginRequest
	if err := request.BindJSON(c, &dto); err != nil {
		response.Error(c, err)
		return
	}
	if !h.accountLimit.allow(strings.ToLower(*dto.Username), time.Now()) {
		rateLimited(c)
		return
	}
	p, err := h.service.Login(c.Request.Context(), *dto.Username, *dto.Password)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, publicTokens(p))
}
func (h *Handler) refresh(c *gin.Context) {
	var dto refreshRequest
	if err := request.BindJSON(c, &dto); err != nil {
		response.Error(c, err)
		return
	}
	p, err := h.service.Refresh(c.Request.Context(), *dto.RefreshToken)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, publicTokens(p))
}
func (h *Handler) logout(c *gin.Context) {
	p, _ := CurrentPrincipal(c)
	if err := h.service.Logout(c.Request.Context(), p); err != nil {
		writeError(c, err)
		return
	}
	response.NoContent(c)
}

type updateProfileRequest struct {
	Nickname *string `json:"nickname"`
}

func (r updateProfileRequest) Validate() []response.ValidationDetail {
	if r.Nickname == nil {
		return []response.ValidationDetail{{Field: "nickname", Reason: "required"}}
	}
	if len(*r.Nickname) > 256 {
		return []response.ValidationDetail{{Field: "nickname", Reason: "length"}}
	}
	return nil
}

type changePasswordRequest struct {
	CurrentPassword *string `json:"currentPassword"`
	NewPassword     *string `json:"newPassword"`
}

func (r changePasswordRequest) Validate() []response.ValidationDetail {
	d := requiredText(r.CurrentPassword, "currentPassword", 72)
	d = append(d, requiredText(r.NewPassword, "newPassword", 72)...)
	return d
}

func (h *Handler) updateProfile(c *gin.Context) {
	p, _ := CurrentPrincipal(c)
	var dto updateProfileRequest
	if err := request.BindJSON(c, &dto); err != nil {
		response.Error(c, err)
		return
	}
	ps, ok := h.service.(profileService)
	if !ok {
		response.Error(c, response.Internal(errors.New("profile service unavailable")))
		return
	}
	user, err := ps.UpdateNickname(c.Request.Context(), p.User.ID, *dto.Nickname)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, publicUser(user))
}

func (h *Handler) changePassword(c *gin.Context) {
	p, _ := CurrentPrincipal(c)
	now := time.Now()
	if !h.ipLimit.allow(c.ClientIP(), now) || !h.accountLimit.allow("pwd:"+strconv.FormatUint(p.User.ID, 10), now) {
		rateLimited(c)
		return
	}
	var dto changePasswordRequest
	if err := request.BindJSON(c, &dto); err != nil {
		response.Error(c, err)
		return
	}
	type familyPasswordService interface {
		ChangePasswordForFamily(ctx context.Context, userID uint64, keepFamilyID, currentPassword, newPassword string) error
	}
	var err error
	if fps, ok := h.service.(familyPasswordService); ok {
		err = fps.ChangePasswordForFamily(c.Request.Context(), p.User.ID, p.FamilyID, *dto.CurrentPassword, *dto.NewPassword)
	} else if ps, ok := h.service.(profileService); ok {
		err = ps.ChangePassword(c.Request.Context(), p.User.ID, *dto.CurrentPassword, *dto.NewPassword)
	} else {
		response.Error(c, response.Internal(errors.New("profile service unavailable")))
		return
	}
	if err != nil {
		if errors.Is(err, identity.ErrInvalidCredentials) {
			response.Error(c, response.NewError(20004, 400, "当前密码不正确", nil))
			return
		}
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"updated": true})
}

func rateLimited(c *gin.Context) {
	c.Header("Retry-After", "60")
	response.Error(c, response.NewError(20003, 429, "请求过于频繁，请稍后重试", nil))
}
func writeError(c *gin.Context, err error) {
	var validation *identity.ValidationError
	switch {
	case errors.Is(err, identity.ErrInvalidCredentials), errors.Is(err, identity.ErrUnauthenticated):
		response.Error(c, response.Unauthorized())
	case errors.Is(err, identity.ErrUsernameTaken):
		response.Error(c, response.NewError(20002, 409, "用户名已被使用", nil))
	case errors.Is(err, identity.ErrRateLimited):
		rateLimited(c)
	case errors.As(err, &validation):
		response.Error(c, response.ValidationFailed([]response.ValidationDetail{{Field: validation.Field, Reason: validation.Reason}}))
	case errors.Is(err, identity.ErrInvalidInput):
		response.Error(c, response.ValidationFailed([]response.ValidationDetail{{Field: "request", Reason: "invalid"}}))
	default:
		response.Error(c, response.Internal(err))
	}
}
