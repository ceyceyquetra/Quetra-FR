-- Quetra FR: isleri karelere yayma ve sure olcumu
--
-- Agir isler ayni karede yapilinca oyun anlik takilir. turns() listedeki isleri her karede
-- bir tane yapar; run() uzun suren isi gunluge yazar (oturumda en cok 40 satir).

return function(K: any): any
    local M: { [string]: any } = { told = 0, worst = {} }
    local LONG = 8 -- ms
    local clock = vise.perf.now_ms

    function M.run(name: string, fn: (...any) -> ...any, ...: any)
        local t = clock()
        fn(...)
        local d = clock() - t
        if d > LONG and M.told < 40 and d > (M.worst[name] or 0) * 0.7 then
            M.worst[name] = math.max(d, M.worst[name] or 0)
            M.told += 1
            vise.log(string.format("quetra_fr: sure %s %.1f ms", name, d))
        end
    end

    -- list: { { ad, islem(dt) } }; every: bir turun en az suresi
    function M.turns(every: number, list: { any }): (number) -> ()
        local i, since, dt = #list + 1, every, every
        return function(d: number)
            since += d
            if i > #list then
                if since < every then
                    return
                end
                i, dt, since = 1, since, 0
            end
            local job = list[i]
            i += 1
            M.run(job[1], job[2], dt)
        end
    end
    return M
end
