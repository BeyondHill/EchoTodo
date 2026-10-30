package api

import (
	"context"
	"errors"

	"github.com/gin-gonic/gin"
	identityapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity/api"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/request"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/response"
)

type Service interface {
	Load(context.Context, uint64) (workspace.Snapshot, error)
	Save(context.Context, uint64, uint64, workspace.Workspace) (workspace.Snapshot, error)
}
type Handler struct{ service Service }

type recordService interface {
	Apply(context.Context, uint64, workspace.ChangeSet) (workspace.Snapshot, error)
	Import(context.Context, uint64, uint64, workspace.Workspace) (workspace.Snapshot, error)
}

func NewHandler(service Service) *Handler { return &Handler{service: service} }
func (h *Handler) RegisterRoutes(protected *gin.RouterGroup) {
	protected.GET("/workspace", h.load)
	protected.PUT("/workspace", h.save)
	protected.POST("/workspace/changes", h.apply)
	protected.POST("/workspace/import", h.importWorkspace)
}
func (h *Handler) load(c *gin.Context) {
	p, ok := identityapi.CurrentPrincipal(c)
	if !ok {
		response.Error(c, response.Unauthorized())
		return
	}
	v, err := h.service.Load(c.Request.Context(), p.User.ID)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, v)
}
func (h *Handler) save(c *gin.Context) {
	response.Error(c, response.NewError(10006, 410, "旧版工作区整份保存接口已停用，请升级客户端后按记录保存", nil))
}
func (h *Handler) importWorkspace(c *gin.Context) {
	p, ok := identityapi.CurrentPrincipal(c)
	if !ok {
		response.Error(c, response.Unauthorized())
		return
	}
	var dto ImportRequest
	if err := request.BindJSON(c, &dto); err != nil {
		response.Error(c, err)
		return
	}
	service, ok := h.service.(recordService)
	if !ok {
		response.Error(c, response.Internal(errors.New("record service unavailable")))
		return
	}
	v, err := service.Import(c.Request.Context(), p.User.ID, *dto.ExpectedServerRevision, *dto.Workspace)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, v)
}
func (h *Handler) apply(c *gin.Context) {
	p, ok := identityapi.CurrentPrincipal(c)
	if !ok {
		response.Error(c, response.Unauthorized())
		return
	}
	var dto ChangesRequest
	if err := request.BindJSON(c, &dto); err != nil {
		response.Error(c, err)
		return
	}
	service, ok := h.service.(recordService)
	if !ok {
		response.Error(c, response.Internal(errors.New("record service unavailable")))
		return
	}
	v, err := service.Apply(c.Request.Context(), p.User.ID, dto.ChangeSet)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, v)
}
func writeError(c *gin.Context, err error) {
	var validation *workspace.ValidationError
	switch {
	case errors.Is(err, workspace.ErrConflict):
		response.Error(c, response.NewError(30001, 409, "远端数据已更新，请重新读取后核对修改", nil))
	case errors.As(err, &validation):
		response.Error(c, response.ValidationFailed([]response.ValidationDetail{{Field: validation.Field, Reason: validation.Reason}}))
	case errors.Is(err, workspace.ErrInvalidWorkspace):
		response.Error(c, response.ValidationFailed([]response.ValidationDetail{{Field: "workspace", Reason: "invalid"}}))
	default:
		response.Error(c, response.Internal(err))
	}
}
