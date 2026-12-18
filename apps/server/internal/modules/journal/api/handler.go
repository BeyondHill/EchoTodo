package api

import (
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"

	identityapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity/api"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/journal"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/request"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/response"
)

type Handler struct {
	service *journal.Service
}

func NewHandler(service *journal.Service) *Handler {
	return &Handler{service: service}
}

func (h *Handler) RegisterRoutes(protected *gin.RouterGroup) {
	protected.GET("/focus-sessions", h.listFocus)
	protected.PUT("/focus-sessions", h.mergeFocus)
	protected.GET("/review-notes", h.listReviewNotes)
	protected.PUT("/review-notes/:day", h.saveReviewNote)
	protected.GET("/echo-inbox", h.listEchoInbox)
}

func requiredUserID(c *gin.Context) (uint64, bool) {
	p, ok := identityapi.CurrentPrincipal(c)
	if !ok {
		response.Error(c, response.Unauthorized())
		return 0, false
	}
	return p.User.ID, true
}

func (h *Handler) listFocus(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	records, err := h.service.ListFocusRecords(c.Request.Context(), uid)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"records": records})
}

type mergeFocusRequest struct {
	Records []journal.FocusRecord `json:"records"`
}

func (h *Handler) mergeFocus(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	var req mergeFocusRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	records, err := h.service.MergeFocusRecords(c.Request.Context(), uid, req.Records)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"records": records})
}

func (h *Handler) listReviewNotes(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	notes, err := h.service.ListReviewNotes(c.Request.Context(), uid)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"notes": notes})
}

type saveReviewNoteRequest struct {
	Note string `json:"note"`
}

func (h *Handler) saveReviewNote(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	var req saveReviewNoteRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	day := c.Param("day")
	saved, err := h.service.SaveReviewNote(c.Request.Context(), uid, day, req.Note)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"day": day, "note": saved})
}

func (h *Handler) listEchoInbox(c *gin.Context) {
	uid, ok := requiredUserID(c)
	if !ok {
		return
	}
	inbox, err := h.service.ListEchoInbox(c.Request.Context(), uid, c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, inbox)
}

func writeError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, journal.ErrValidation):
		response.Error(c, response.NewError(50001, http.StatusUnprocessableEntity, err.Error(), nil))
	default:
		response.Error(c, response.Internal(err))
	}
}
