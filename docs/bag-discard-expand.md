# 背包丢弃与扩容

- 丢弃复用 1028/1029：请求 `{slot, count}`，数量必须为正且不超过该格持有量。客户端二次确认销毁整组；物品永久消失、不生成地面掉落、金币不变。服务端支持部分数量销毁。
- 扩容请求 1102 `{}`，结果 1103 `{ok,msg}`。费用和容量完全由服务端决定；成功后通过 1026 全量同步。
- `server/configs/bag.yaml`：`initial: 40`、`step: 8`、`maximum: 80`、`cost: 50000`。最大容量受存储安全上限 80 限制，非法配置启动失败。降低配置上限不删除已经购买的格子。
- 1026 新增 `capacity`、`maximum`、`expandStep`、`expandCost`。旧存档没有容量时取配置初始值。容量、金币和物品同一玩家 JSON 文档持久化；保存失败回滚本次修改。
- 客户端每页最多 40 格，扩容后通过页码按钮访问新增格子，保留现有小屏点击尺寸。内部装备按钮索引从 80 开始（不影响协议装备部位字符串）。
- 商店、交易、强化和混沌仅调整容量边界及可用槽切片，没有改价格、材料或业务规则。

## 验证

执行日志：`~/workspace/mu-game-work/bag-discard-expand-pi7.log`。

- `go vet ./...`：exit 0。
- `go test ./...`：8 个测试包通过，2 个无测试文件包；新增 3 个背包测试函数。
- `godot --headless --editor --import --quit`：exit 0，最终导入无 GDScript 错误。
- `bag_equip_verify`：67 PASS、0 failures（Xvfb/OpenGL）。
- `playable_smoke`：exit 0、2 PASS 总结。
- `inventory_test`：4 PASS、0 failures。
- `bag_discard_expand_verify`：32 PASS、0 failures；覆盖 1280×720 和 844×390 的确认框、扩容按钮边界与文字最小尺寸、48 格第二页 8 格、80 格禁用及服务端同步前不修改本地状态。
- 截图 6 张：`~/workspace/verification/bag-discard-expand/` 下 `discard_*`、`expand_confirm_*`、`expanded_*`。运行模型不支持图像输入，未声称肉眼验收；布局用运行时边界断言验证，并用 OCR 核对小屏确认警告文字。

Headless 运行仍有项目现有 dummy renderer 的 `Parameter m is null` 与退出资源告警；图形模式 bag/equip 和新增验证均 exit 0。
