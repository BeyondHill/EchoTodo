# Taskloom · 慢慢獭 V1

这里保留六张用户确认的原始 PNG，不覆盖原图。`master` 是 idle 母版；其余文件名对应 focus、happy、celebrate、tired、encourage。

Web 的透明派生图位于 `apps/web/src/assets/pet/`，统一为 512px 方形画布，脚底基线为 y=466。边缘连通近白区域离线去除，内部米杏色保留。单图约 150–166KB，浅/深底检查图为 `preview.jpg`，不从运行入口加载。

使用本地已有 Python、Pillow、numpy 运行 `apps/web/scripts/prepare-pet.py` 可重新生成。不要用简单全图白色删除替代边缘连通处理。

当前六张图是状态插画，不是连续动作帧。Web 只进行整体呼吸、短暂轻弹和静态切换；后续各端可以复用原图另做适配。
