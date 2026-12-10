return function(plant, params)
    local plant_name_xy = plant.name .. " at (" .. plant.x .. ", " .. plant.y .. ")"
    local job_name = "Watering " .. plant.name

    if not plant.age and not plant.planted_at then
        toast(plant_name_xy .. " has not been planted yet. Skipping.", "warn")
        return
    end

    if plant.age then
      plant_age = plant.age
    else
      plant_age = math.ceil((os.time() - to_unix(plant.planted_at)) / 86400)
    end

    -- Get water curve and water amount in mL
    local water_curve, water_ml
    if plant.water_curve_id then
        water_curve = get_curve(plant.water_curve_id)
        water_ml = water_curve.day(plant_age)
    else
        toast(plant_name_xy .. " has no assigned water curve. Skipping.", "warn")
        return
    end

    -- Get watering nozzle
    local tool_name = params and params.tool_name
    local tool
    if tool_name then
        tool = get_tool{name = tool_name}
        if not tool then
            toast('Tool "' .. tool_name .. '" not found', 'warn')
            return
        end
    else
        tool = get_tool{type = "watering_nozzle"}
        if not tool then
            toast('Watering nozzle not found', 'warn')
            return
        end
    end

    -- Move to the plant
    set_job(job_name, { status = "Moving" })
    local position = resolve_tool_move{
        id = tool.id,
        x = plant.x,
        y = plant.y
    }
    position.z = safe_z()
    if not verify_in_bounds(position) then
        fail()
        return
    end
    move(position)

    -- Water the plant
    set_job(job_name, { status = "Watering", percent = 50 })
    send_message("info", "Watering " .. plant_age .. " day old " .. plant.name .. " " .. water_ml .. "mL")
    dispense(water_ml, params)
    complete_job(job_name)
end
