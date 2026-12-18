package api

import (
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/hall"
	identityapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity/api"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/request"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/response"
)

type Handler struct {
	service *hall.Service
}

func NewHandler(service *hall.Service) *Handler {
	return &Handler{service: service}
}

func (h *Handler) RegisterRoutes(v1 *gin.RouterGroup, optionalAuth, requireAuth gin.HandlerFunc) {
	group := v1.Group("/habit-hall")

	// Browsing hall & viewing public habit details work for both guests and logged-in users.
	group.GET("", optionalAuth, h.listHall)
	group.GET("/mine", requireAuth, h.listMine)
	group.POST("", requireAuth, h.create)

	group.GET("/:habitId", optionalAuth, h.getDetail)
	group.PATCH("/:habitId", requireAuth, h.update)
	group.DELETE("/:habitId", requireAuth, h.delete)
	group.POST("/:habitId/join", requireAuth, h.join)
	group.POST("/:habitId/leave", requireAuth, h.leave)
	group.POST("/:habitId/checkin", requireAuth, h.checkIn)
	group.POST("/:habitId/echo", requireAuth, h.echo)
}

func optionalUserID(c *gin.Context) uint64 {
	if p, ok := identityapi.CurrentPrincipal(c); ok {
		return p.User.ID
	}
	return 0
}

func requiredUserID(c *gin.Context) (uint64, bool) {
	p, ok := identityapi.CurrentPrincipal(c)
	if !ok {
		response.Error(c, response.Unauthorized())
		return 0, false
	}
	return p.User.ID, true
}

func (h *Handler) listHall(c *gin.Context) {
	joined := c.Query("joined") == "true" || c.Query("joined") == "1"
	items, err := h.service.ListHall(c.Request.Context(), optionalUserID(c), hall.ListHallInput{
		Day:        c.Query("day"),
		Category:   c.Query("category"),
		Query:      c.Query("q"),
		Sort:       c.Query("sort"),
		JoinedOnly: joined,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"items": items})
}

func (h *Handler) listMine(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	items, err := h.service.ListMine(c.Request.Context(), uid, c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"items": items})
}

func (h *Handler) getDetail(c *gin.Context) {
	detail, err := h.service.GetDetail(c.Request.Context(), optionalUserID(c), c.Param("habitId"), c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type createRequest struct {
	Title      string `json:"title"`
	Note       string `json:"note"`
	Category   string `json:"category"`
	Color      string `json:"color"`
	Visibility string `json:"visibility"`
	MaxMembers *int   `json:"maxMembers"`
	Day        string `json:"day"`
}

func (h *Handler) create(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	var req createRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.Create(c.Request.Context(), uid, hall.CreateHabitInput{
		Title:      req.Title,
		Note:       req.Note,
		Category:   req.Category,
		Color:      req.Color,
		Visibility: req.Visibility,
		MaxMembers: req.MaxMembers,
		Day:        req.Day,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type updateRequest struct {
	Title      *string `json:"title"`
	Note       *string `json:"note"`
	Category   *string `json:"category"`
	Color      *string `json:"color"`
	Visibility *string `json:"visibility"`
	MaxMembers *int    `json:"maxMembers"`
	Day        string  `json:"day"`
}

func (h *Handler) update(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	var req updateRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.Update(c.Request.Context(), uid, c.Param("habitId"), hall.UpdateHabitInput{
		Title:      req.Title,
		Note:       req.Note,
		Category:   req.Category,
		Color:      req.Color,
		Visibility: req.Visibility,
		MaxMembers: req.MaxMembers,
		Day:        req.Day,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

func (h *Handler) delete(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	if err := h.service.Delete(c.Request.Context(), uid, c.Param("habitId")); err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"deleted": true})
}

type dayRequest struct {
	Day string `json:"day"`
}

func (h *Handler) join(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	var req dayRequest
	if c.Request.ContentLength > 0 {
		if err := request.BindJSON(c, &req); err != nil {
			response.Error(c, err)
			return
		}
	}
	day := req.Day
	if day == "" {
		day = c.Query("day")
	}
	detail, err := h.service.Join(c.Request.Context(), uid, c.Param("habitId"), day)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

func (h *Handler) leave(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	if err := h.service.Leave(c.Request.Context(), uid, c.Param("habitId")); err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"left": true})
}

func (h *Handler) checkIn(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	var req dayRequest
	if c.Request.ContentLength > 0 {
		if err := request.BindJSON(c, &req); err != nil {
			response.Error(c, err)
			return
		}
	}
	day := req.Day
	if day == "" {
		day = c.Query("day")
	}
	detail, err := h.service.CheckIn(c.Request.Context(), uid, c.Param("habitId"), day)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type echoRequest struct {
	TargetUserID uint64 `json:"targetUserId"`
	Day          string `json:"day"`
}

func (h *Handler) echo(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	var req echoRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.Echo(c.Request.Context(), uid, c.Param("habitId"), req.TargetUserID, req.Day)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

func writeError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, hall.ErrValidation), errors.Is(err, hall.ErrCheckinDate):
		response.Error(c, response.NewError(response.CodeValidationFailed, http.StatusUnprocessableEntity, err.Error(), nil))
	case errors.Is(err, hall.ErrForbidden), errors.Is(err, hall.ErrNotJoined):
		response.Error(c, response.NewError(40301, http.StatusForbidden, err.Error(), nil))
	case errors.Is(err, hall.ErrNotFound):
		response.Error(c, response.NewError(40401, http.StatusNotFound, "打卡不存在或已设为私密", nil))
	case errors.Is(err, hall.ErrHabitFull):
		response.Error(c, response.NewError(40902, http.StatusConflict, "该公开打卡人数已满", nil))
	case errors.Is(err, hall.ErrJoinedLimit):
		response.Error(c, response.NewError(40903, http.StatusConflict, "你加入的大厅打卡已达上限（30个）", nil))
	case errors.Is(err, hall.ErrConflict):
		response.Error(c, response.NewError(40901, http.StatusConflict, err.Error(), nil))
	default:
		response.Error(c, response.Internal(err))
	}
}
