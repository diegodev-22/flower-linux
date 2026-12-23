local subscription

local function perform(context, action, target)
    local code = ('require("config.flowerarch_windows").task_action(%q,%q,%q,%q,%s)')
        :format(context.output, context.workspace, context.task.id, action, tostring(target))
    noctalia.runAsync({ "hyprctl", "eval", code })
    panel.close()
end

function onOpen()
    local context = noctalia.state.get("task")
    if not context or not context.task then panel.close(); return end
    local task = context.task
    subscription = noctalia.compositor.subscribe(nil, function(event)
        if event == "workspacev2" or event == "activespecialv2" or event == "focusedmonv2" or event == "reset" then
            panel.close()
        end
    end)
    local items = {
        ui.row({ gap = 6, align = "center" }, {
            ui.label({
                text = task.title ~= "" and task.title or task.class,
                maxLines = 1, maxWidth = 220, fontWeight = "bold", flexGrow = 1,
            }),
            ui.button({
                glyph = "x", width = 24, height = 26, variant = "ghost", tooltip = "Close menu",
                onClick = function() panel.close() end,
            }),
        }),
    }
    if not task.protected then
        items[#items + 1] = ui.button({
            text = task.minimized and "Restore window" or "Minimize",
            onClick = function() perform(context, task.minimized and "restore" or "minimize") end,
        })
        if not task.minimized then
            items[#items + 1] = ui.button({
                text = task.maximized and "Restore size" or "Maximize",
                onClick = function() perform(context, task.maximized and "unmaximize" or "maximize") end,
            })
            local destinations = {}
            for number = 1, 9 do
                destinations[number] = ui.button({
                    text = tostring(number),
                    width = 25,
                    height = 28,
                    variant = "ghost",
                    onClick = function() perform(context, "move", number) end,
                })
            end
            items[#items + 1] = ui.label({ text = "Move to workspace" })
            items[#items + 1] = ui.row({ gap = 1 }, destinations)
        end
    end
    items[#items + 1] = ui.button({
        text = "Close window", variant = "destructive",
        onClick = function() perform(context, "close") end,
    })
    panel.render(ui.column({ gap = 6, padding = 10, align = "stretch" }, items))
end

function onClose()
    if subscription then
        noctalia.compositor.unsubscribe(subscription)
        subscription = nil
    end
    noctalia.state.set("task", nil)
end
