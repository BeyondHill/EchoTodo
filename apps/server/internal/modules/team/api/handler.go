package api

import (
	"errors"
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"

	identityapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity/api"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/team"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/request"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/response"
)

type Handler struct {
	service *team.Service
}

func NewHandler(service *team.Service) *Handler {
	return &Handler{service: service}
}

func (h *Handler) RegisterRoutes(protected *gin.RouterGroup) {
	teams := protected.Group("/teams")
	teams.GET("", h.listTeams)
	teams.GET("/my-tasks", h.listMyTasks)
	teams.GET("/my-projects", h.listMyProjects)
	teams.POST("", h.createTeam)
	teams.POST("/join", h.joinTeam)

	teams.GET("/:teamId", h.getTeamDetail)
	teams.PATCH("/:teamId", h.updateTeam)
	teams.POST("/:teamId/invite-code", h.rotateInviteCode)
	teams.POST("/:teamId/leave", h.leaveTeam)
	teams.DELETE("/:teamId", h.deleteTeam)
	teams.DELETE("/:teamId/members/:userId", h.removeMember)

	teams.POST("/:teamId/habits", h.createHabit)
	teams.DELETE("/:teamId/habits/:habitId", h.deleteHabit)
	teams.POST("/:teamId/habits/:habitId/checkin", h.checkInHabit)
	teams.POST("/:teamId/habits/:habitId/echo", h.echoHabitCheckin)

	teams.POST("/:teamId/projects", h.createProject)
	teams.PATCH("/:teamId/projects/:projectId", h.updateProject)
	teams.DELETE("/:teamId/projects/:projectId", h.deleteProject)

	teams.POST("/:teamId/tasks", h.createTask)
	teams.PATCH("/:teamId/tasks/:taskId", h.updateTask)
	teams.DELETE("/:teamId/tasks/:taskId", h.deleteTask)

	teams.POST("/:teamId/rewards", h.createReward)
	teams.POST("/:teamId/rewards/:rewardId/redeem", h.redeemReward)
	teams.DELETE("/:teamId/rewards/:rewardId", h.deleteReward)
}

func currentUserID(c *gin.Context) (uint64, bool) {
	p, ok := identityapi.CurrentPrincipal(c)
	if !ok {
		response.Error(c, response.Unauthorized())
		return 0, false
	}
	return p.User.ID, true
}

func (h *Handler) listTeams(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	list, err := h.service.ListTeams(c.Request.Context(), uid, c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"teams": list})
}

func (h *Handler) listMyTasks(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	items, err := h.service.ListMyTasks(c.Request.Context(), uid, c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"items": items})
}

func (h *Handler) listMyProjects(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	items, err := h.service.ListMyProjects(c.Request.Context(), uid, c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"items": items})
}

func (h *Handler) getTeamDetail(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	detail, err := h.service.GetTeamDetail(c.Request.Context(), uid, c.Param("teamId"), c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type createTeamRequest struct {
	Name  string `json:"name"`
	Motto string `json:"motto"`
	Day   string `json:"day"`
}

func (h *Handler) createTeam(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req createTeamRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.CreateTeam(c.Request.Context(), uid, team.CreateTeamInput{
		Name:  req.Name,
		Motto: req.Motto,
		Day:   req.Day,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type joinTeamRequest struct {
	InviteCode string `json:"inviteCode"`
	Day        string `json:"day"`
}

func (h *Handler) joinTeam(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req joinTeamRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.JoinTeam(c.Request.Context(), uid, req.InviteCode, req.Day)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type updateTeamRequest struct {
	Name  string `json:"name"`
	Motto string `json:"motto"`
	Day   string `json:"day"`
}

func (h *Handler) updateTeam(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req updateTeamRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.UpdateTeam(c.Request.Context(), uid, c.Param("teamId"), team.UpdateTeamInput{
		Name:  req.Name,
		Motto: req.Motto,
		Day:   req.Day,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type dayOnlyRequest struct {
	Day string `json:"day"`
}

func (h *Handler) rotateInviteCode(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	day := c.Query("day")
	if c.Request.ContentLength > 0 {
		var req dayOnlyRequest
		if err := request.BindJSON(c, &req); err != nil {
			response.Error(c, err)
			return
		}
		if req.Day != "" {
			day = req.Day
		}
	}
	detail, err := h.service.RotateInviteCode(c.Request.Context(), uid, c.Param("teamId"), day)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

func (h *Handler) leaveTeam(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	if err := h.service.LeaveTeam(c.Request.Context(), uid, c.Param("teamId")); err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"left": true})
}

func (h *Handler) deleteTeam(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	if err := h.service.DeleteTeam(c.Request.Context(), uid, c.Param("teamId")); err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, gin.H{"deleted": true})
}

func (h *Handler) removeMember(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	targetID, err := strconv.ParseUint(c.Param("userId"), 10, 64)
	if err != nil || targetID == 0 {
		response.Error(c, response.BadRequest("成员编号无效", err))
		return
	}
	detail, err := h.service.RemoveMember(c.Request.Context(), uid, c.Param("teamId"), targetID, c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type createHabitRequest struct {
	Title string `json:"title"`
	Note  string `json:"note"`
	Color string `json:"color"`
	Day   string `json:"day"`
}

func (h *Handler) createHabit(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req createHabitRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.CreateHabit(c.Request.Context(), uid, c.Param("teamId"), team.CreateHabitInput{
		Title: req.Title,
		Note:  req.Note,
		Color: req.Color,
		Day:   req.Day,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

func (h *Handler) deleteHabit(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	detail, err := h.service.DeleteHabit(c.Request.Context(), uid, c.Param("teamId"), c.Param("habitId"), c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type checkInHabitRequest struct {
	Day string `json:"day"`
}

func (h *Handler) checkInHabit(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req checkInHabitRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.CheckInHabit(c.Request.Context(), uid, c.Param("teamId"), c.Param("habitId"), req.Day)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type echoHabitRequest struct {
	TargetUserID string `json:"targetUserId"`
	Day          string `json:"day"`
}

func (h *Handler) echoHabitCheckin(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req echoHabitRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	targetID, err := strconv.ParseUint(req.TargetUserID, 10, 64)
	if err != nil || targetID == 0 {
		response.Error(c, response.BadRequest("队友编号无效", err))
		return
	}
	detail, err := h.service.EchoHabitCheckin(c.Request.Context(), uid, c.Param("teamId"), c.Param("habitId"), targetID, req.Day)
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type initialProjectTaskDTO struct {
	Title      string  `json:"title"`
	StageTitle string  `json:"stageTitle"`
	Status     string  `json:"status"`
	DueOn      *string `json:"dueOn"`
}

type createProjectRequest struct {
	Title        string                  `json:"title"`
	Description  string                  `json:"description"`
	Color        string                  `json:"color"`
	StartOn      *string                 `json:"startOn"`
	DueOn        *string                 `json:"dueOn"`
	Notes        string                  `json:"notes"`
	InitialTasks []initialProjectTaskDTO `json:"initialTasks"`
	Day          string                  `json:"day"`
}

func (h *Handler) createProject(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req createProjectRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	initTasks := make([]team.InitialProjectTask, 0, len(req.InitialTasks))
	for _, it := range req.InitialTasks {
		initTasks = append(initTasks, team.InitialProjectTask{Title: it.Title, StageTitle: it.StageTitle, Status: it.Status, DueOn: it.DueOn})
	}
	detail, err := h.service.CreateProject(c.Request.Context(), uid, c.Param("teamId"), team.CreateProjectInput{
		Title:        req.Title,
		Description:  req.Description,
		Color:        req.Color,
		StartOn:      req.StartOn,
		DueOn:        req.DueOn,
		Notes:        req.Notes,
		InitialTasks: initTasks,
		Day:          req.Day,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type updateProjectRequest struct {
	Title        *string `json:"title"`
	Description  *string `json:"description"`
	Color        *string `json:"color"`
	Status       *string `json:"status"`
	StartOn      *string `json:"startOn"`
	ClearStartOn bool    `json:"clearStartOn"`
	DueOn        *string `json:"dueOn"`
	ClearDueOn   bool    `json:"clearDueOn"`
	Notes        *string `json:"notes"`
	Day          string  `json:"day"`
}

func (h *Handler) updateProject(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req updateProjectRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.UpdateProject(c.Request.Context(), uid, c.Param("teamId"), c.Param("projectId"), team.UpdateProjectInput{
		Title:        req.Title,
		Description:  req.Description,
		Color:        req.Color,
		Status:       req.Status,
		StartOn:      req.StartOn,
		ClearStartOn: req.ClearStartOn,
		DueOn:        req.DueOn,
		ClearDueOn:   req.ClearDueOn,
		Notes:        req.Notes,
		Day:          req.Day,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

func (h *Handler) deleteProject(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	detail, err := h.service.DeleteProject(c.Request.Context(), uid, c.Param("teamId"), c.Param("projectId"), c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type createTaskRequest struct {
	ProjectID   *string `json:"projectId"`
	Title       string  `json:"title"`
	Note        string  `json:"note"`
	StageTitle  string  `json:"stageTitle"`
	ScheduledOn *string `json:"scheduledOn"`
	DueOn       *string `json:"dueOn"`
	AssignToMe  bool    `json:"assignToMe"`
	Day         string  `json:"day"`
}

func (h *Handler) createTask(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req createTaskRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.CreateTask(c.Request.Context(), uid, c.Param("teamId"), team.CreateTaskInput{
		ProjectID:   req.ProjectID,
		Title:       req.Title,
		Note:        req.Note,
		StageTitle:  req.StageTitle,
		ScheduledOn: req.ScheduledOn,
		DueOn:       req.DueOn,
		AssignToMe:  req.AssignToMe,
		Day:         req.Day,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type updateTaskRequest struct {
	ProjectID        *string `json:"projectId"`
	ClearProjectID   bool    `json:"clearProjectId"`
	Title            *string `json:"title"`
	Note             *string `json:"note"`
	StageTitle       *string `json:"stageTitle"`
	ScheduledOn      *string `json:"scheduledOn"`
	ClearScheduledOn bool    `json:"clearScheduledOn"`
	DueOn            *string `json:"dueOn"`
	ClearDueOn       bool    `json:"clearDueOn"`
	Claim            bool    `json:"claim"`
	Unclaim          bool    `json:"unclaim"`
	Status           *string `json:"status"`
	Day              string  `json:"day"`
}

func (h *Handler) updateTask(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req updateTaskRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.UpdateTask(c.Request.Context(), uid, c.Param("teamId"), c.Param("taskId"), team.UpdateTaskInput{
		ProjectID:        req.ProjectID,
		ClearProjectID:   req.ClearProjectID,
		Title:            req.Title,
		Note:             req.Note,
		StageTitle:       req.StageTitle,
		ScheduledOn:      req.ScheduledOn,
		ClearScheduledOn: req.ClearScheduledOn,
		DueOn:            req.DueOn,
		ClearDueOn:       req.ClearDueOn,
		Claim:            req.Claim,
		Unclaim:          req.Unclaim,
		Status:           req.Status,
		Day:              req.Day,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

func (h *Handler) deleteTask(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	detail, err := h.service.DeleteTask(c.Request.Context(), uid, c.Param("teamId"), c.Param("taskId"), c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type createRewardRequest struct {
	Title       string  `json:"title"`
	Note        string  `json:"note"`
	TargetKind  string  `json:"targetKind"`
	HabitID     *string `json:"habitId"`
	TargetCount int     `json:"targetCount"`
	Day         string  `json:"day"`
}

func (h *Handler) createReward(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req createRewardRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.CreateReward(c.Request.Context(), uid, c.Param("teamId"), team.CreateRewardInput{
		Title:       req.Title,
		Note:        req.Note,
		TargetKind:  req.TargetKind,
		HabitID:     req.HabitID,
		TargetCount: req.TargetCount,
		Day:         req.Day,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

type redeemRewardRequest struct {
	Day  string  `json:"day"`
	Note *string `json:"note"`
}

func (h *Handler) redeemReward(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	var req redeemRewardRequest
	if err := request.BindJSON(c, &req); err != nil {
		response.Error(c, err)
		return
	}
	detail, err := h.service.RedeemReward(c.Request.Context(), uid, c.Param("teamId"), c.Param("rewardId"), team.RedeemRewardInput{
		Day:  req.Day,
		Note: req.Note,
	})
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

func (h *Handler) deleteReward(c *gin.Context) {
	uid, ok := currentUserID(c)
	if !ok {
		return
	}
	detail, err := h.service.DeleteReward(c.Request.Context(), uid, c.Param("teamId"), c.Param("rewardId"), c.Query("day"))
	if err != nil {
		writeError(c, err)
		return
	}
	response.OK(c, detail)
}

func writeError(c *gin.Context, err error) {
	var validation *team.ValidationError
	switch {
	case errors.As(err, &validation):
		response.Error(c, response.NewError(response.CodeValidationFailed, http.StatusUnprocessableEntity, validation.Error(), nil))
	case errors.Is(err, team.ErrNotFound):
		response.Error(c, response.NotFound())
	case errors.Is(err, team.ErrInvalidInviteCode):
		response.Error(c, response.NewError(40001, http.StatusNotFound, "找不到对应的邀请码，请核对后再试", nil))
	case errors.Is(err, team.ErrForbidden):
		response.Error(c, response.NewError(40003, http.StatusForbidden, "没有执行此操作的权限", nil))
	case errors.Is(err, team.ErrTeamFull):
		response.Error(c, response.NewError(40009, http.StatusConflict, "小队已满 12 人，暂时无法加入", nil))
	case errors.Is(err, team.ErrTeamLimit):
		response.Error(c, response.NewError(40010, http.StatusConflict, "每个账号最多同时加入 10 个小队", nil))
	case errors.Is(err, team.ErrNotToday):
		response.Error(c, response.NewError(40011, http.StatusUnprocessableEntity, "仅支持当天一键打卡，不支持跨天补卡", nil))
	case errors.Is(err, team.ErrCannotEchoSelf):
		response.Error(c, response.NewError(40012, http.StatusUnprocessableEntity, "不能给自己的打卡点回响哦", nil))
	case errors.Is(err, team.ErrCheckinNotFound):
		response.Error(c, response.NewError(40013, http.StatusNotFound, "还没有找到队友当天的打卡记录", nil))
	case errors.Is(err, team.ErrRewardNotUnlocked):
		response.Error(c, response.NewError(40014, http.StatusConflict, "小队目标尚未达成，还不能兑现心愿", nil))
	case errors.Is(err, team.ErrRewardAlreadyRedeemed):
		response.Error(c, response.NewError(40015, http.StatusConflict, "这份小队心愿已经兑现过了", nil))
	case errors.Is(err, team.ErrOwnerCannotLeave):
		response.Error(c, response.NewError(40016, http.StatusConflict, "队长在小队还有其他成员时不能直接退出，可先解散小队", nil))
	default:
		response.Error(c, response.Internal(err))
	}
}
