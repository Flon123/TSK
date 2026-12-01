do
    local inserts = {
        { 'T1ResearchCentre', {
        } },
    }
    for group, data in inserts do
        for i, id in data[2] do
            if BuildingTemplates[i] and id then
                table.insert(BuildingTemplates[i], {data[1], id})
            end
        end
    end
end
