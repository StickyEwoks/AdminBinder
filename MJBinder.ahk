
#Requires AutoHotkey v2.0
#SingleInstance Force
#UseHook
#DllLoad %A_WinDir%\System32\gdiplus.dll

SetWorkingDir(A_ScriptDir)
if A_Args.Length = 2 && A_Args[1] = "--watch-update" && SubStr(A_ScriptFullPath, -8) = ".ahk.bak" {
    Updater.Watch(Integer(A_Args[2]))
    ExitApp()
}
APP_VERSION := "2.0.36"
A_MaxHotkeysPerInterval := 99000000
A_HotkeyInterval := 99000000
KeyHistory(0)
ListLines(0)
ProcessSetPriority("A")
SetMouseDelay(-1)
SetDefaultMouseSpeed(0)
CoordMode("Pixel", "Window")
CoordMode("Mouse", "Window")
Persistent()


DATA_DIR := A_ScriptDir "\resourcesAHK"
if !FileExist(DATA_DIR) && InStr(FileExist(A_ScriptDir "\ahk"), "D")
    DirMove(A_ScriptDir "\ahk", DATA_DIR)
INI_FILE := DATA_DIR "\Settings.ini"
CMD_FILE := DATA_DIR "\commands.txt"
Th.Load()
Motion.Load()

ThemeFav(id) {
    static cache := Map()
    if id = "" {
        cache := Map()
        return false
    }
    if !cache.Has(id)
        cache[id] := (IniRead(INI_FILE, "ThemeFavs", id, "0") = "1")
    return cache[id]
}

ThemeFavToggle(id) {
    try {
        DirCreate(DATA_DIR)
        if ThemeFav(id)
            IniDelete(INI_FILE, "ThemeFavs", id)
        else
            IniWrite("1", INI_FILE, "ThemeFavs", id)
    } catch as err {
        return SaveError("избранные темы", err)
    }
    ThemeFav("")
}

SideIconList() => ["main", "star", "keys", "set", "ev", "iss", "table", "cheat", "clothes"
    , "check", "pin", "term", "msg", "shield", "headset", "user", "male", "female", "search", "bolt", "play"
    , "list", "eye", "palette", "power", "reload", "save", "pencil", "plus", "minus", "stop", "trash"]

CustomIconPath(id) => DATA_DIR "\icons\" id ".png"

CustomIcons(reload := false) {
    static m := 0
    if !m || reload {
        m := Map()
        raw := ""
        try raw := IniRead(INI_FILE, "CustomIcons")
        for ln in StrSplit(raw, "`n", "`r") {
            p := InStr(ln, "=")
            if !p
                continue
            id := SubStr(ln, 1, p - 1)
            if RegExMatch(id, "^u\d+$") && FileExist(CustomIconPath(id))
                m[id] := (SubStr(ln, p + 1) = "1")
        }
    }
    return m
}

IconNames() {
    out := SideIconList()
    cust := CustomIcons()
    loop 99 {
        if cust.Has("u" A_Index)
            out.Push("u" A_Index)
    }
    return out
}

SideIcon(id, def) {
    v := IniRead(INI_FILE, "SideIcons", id, "")
    if v != "" {
        if CustomIcons().Has(v)
            return v
        for n in SideIconList() {
            if n = v
                return n
        }
    }
    return def
}

HotCond(key, fn) {
    static m := Map()
    if !m.Has(key)
        m[key] := fn
    return m[key]
}

ReadInt(sec, key, def := 0) {
    v := IniRead(INI_FILE, sec, key, def)
    return IsInteger(v) ? Integer(v) : def
}

WriteTextFile(path, text, encoding := "UTF-8") {
    SplitPath(path, , &dir)
    buf := Buffer(520)
    ; GetTempFileName reserves a new file beside the destination.
    if !DllCall("GetTempFileNameW", "Str", dir != "" ? dir : A_WorkingDir, "Str", "mjb", "UInt", 0, "Ptr", buf)
        throw OSError()
    temp := StrGet(buf)
    try {
        f := FileOpen(temp, "w", encoding)
        try {
            if f.Write(text) != StrPut(text, "UTF-8") - 1
                throw Error("Неполная запись файла")
            if !DllCall("FlushFileBuffers", "Ptr", f.Handle)
                throw OSError()
        } finally {
            f.Close()
        }
        FileMove(temp, path, 1)
    } finally {
        if FileExist(temp)
            try FileDelete(temp)
    }
}

class Updater {
    static currentGui := 0

    static StartCheck() => SetTimer(() => Updater.Check(true), -2500)

    static ShowNotice(tag := "", url := "", changes := "") {
        global APP_VERSION
        if this.currentGui
            return
        available := (tag != "")
        owner := Settings.g
        g := Gui("-Caption +Border +Owner" owner.Hwnd)
        g.BackColor := UI.BG
        g.MarginX := 0, g.MarginY := 0
        this.currentGui := g
        W := 700, H := available ? 552 : 246
        card := g.Add("Text", Format("x12 y12 w{} h{} +0xE", W - 24, H - 24), "")
        Gfx.SetImage(card, Gfx.CardBitmap(W - 24, H - 24, "", ""))
        UI.ToBack(card)
        badge := g.Add("Text", "x26 y26 w40 h40 +0xE", "")
        Gfx.SetImage(badge, Gfx.DialogBadgeBitmap(40, 40, available ? "download" : "check"))
        UI.Label(g, 78, 28, 520, 36, "Обновление", Th.s.hi, "s14 bold", Th.s.card)
        UI.Btn(g, W - 54, 28, 28, 28, "", () => Updater.CloseCurrent(), "ghost", Th.c.card, "close")
        UI.Label(g, 26, 78, 648, 32, available ? "Доступна новая версия!" : "Всё обновлено!", Th.s.hi, "s16 bold", Th.s.card)
        UI.Label(g, 26, 112, 648, 26, available
            ? "У вас установлена версия v" APP_VERSION ". Уже доступна версия " tag "."
            : "У вас установлена последняя версия приложения. Обновления не требуются.", Th.s.dim, "s10 norm", Th.s.card)
        versionTag := g.Add("Text", "x26 y148 w120 h24 +0xE", "")
        Gfx.SetImage(versionTag, Gfx.DialogTagBitmap(120, 24, "VERSION " APP_VERSION))
        if available {
            newTag := g.Add("Text", "x156 y148 w130 h24 +0xE", "")
            Gfx.SetImage(newTag, Gfx.DialogTagBitmap(130, 24, "Новая " SubStr(tag, 2)))
            UI.Label(g, 546, 148, 128, 24, "Есть обновление", Th.s.accL, "s9 norm", Th.s.card)
            UI.Label(g, 26, 181, 648, 24, "Что изменилось", Th.s.hi, "s11 bold", Th.s.card)
            notes := UI.Input(g, 26, 208, 648, 232, changes = "" ? "Описание изменений не опубликовано." : changes
                , "Multi ReadOnly +VScroll", true, Th.c.card)
            UI.Dark(notes.edit)
            UI.Label(g, 26, 451, 648, 24, "Нажмите «Обновить»: биндер скачает новую версию и перезапустится.", Th.s.dim, "s10 norm", Th.s.card)
            UI.Btn(g, 26, 486, 316, 40, "Позже", () => Updater.CloseCurrent(), "g", Th.c.card)
            UI.Btn(g, 350, 486, 324, 40, "Обновить", () => Updater.Install(tag, url), "io", Th.c.card)
        } else {
            UI.Label(g, 546, 148, 128, 24, "Версия актуальна", Th.s.dim2, "s9 norm", Th.s.card)
            UI.Btn(g, 26, 179, 648, 40, "Отлично", () => Updater.CloseCurrent(), "g", Th.c.card)
        }
        UI.ApplyZ(g)
        UI.Frame(g)
        g.OnEvent("Escape", (*) => Updater.CloseCurrent())
        g.OnEvent("Close", (*) => Updater.CloseCurrent())
        Hover.Start(g)
        WinGetPos(&sx, &sy, &sw, &sh, "ahk_id " owner.Hwnd)
        sc := A_ScreenDPI / 96
        owner.Opt("+Disabled")
        g.Show(Format("w{} h{} x{} y{}", W, H, sx + Round((sw - W * sc) / 2), sy + Round((sh - H * sc) / 2)))
    }

    static CloseCurrent() {
        if !this.currentGui
            return
        g := this.currentGui
        this.currentGui := 0
        Hover.Stop(g)
        Hover.RemoveGui(g)
        UI.Forget(g)
        try Settings.g.Opt("-Disabled")
        g.Destroy()
        try WinActivate("ahk_id " Settings.g.Hwnd)
    }

    static Validate(path) {
        if RunWait('"' A_AhkPath '" /ErrorStdOut /Validate "' path '"', A_ScriptDir, "Hide") != 0
            throw Error("Новая версия не прошла проверку AutoHotkey")
    }

    ; The backup runs separately until the new instance confirms startup.
    static Watch(parent, timeoutMs := 60000) {
        path := SubStr(A_ScriptFullPath, 1, -4)
        marker := path ".update"
        if ProcessWaitClose(parent, 60) {
            MsgBox("Предыдущий процесс не завершился. Обновлённый биндер не запущен. Резервная копия: " A_ScriptFullPath, "Обновление", "Icon!")
            return
        }
        if !FileExist(marker)
            return
        command := '"' A_AhkPath '" "' path '"'
        try {
            Run(command, A_ScriptDir, , &pid)
            started := DllCall("GetTickCount64", "UInt64")
            while FileExist(marker) && ProcessExist(pid) {
                if DllCall("GetTickCount64", "UInt64") - started >= timeoutMs {
                    answer := MsgBox("Новая версия не подтвердила запуск. Для восстановления закройте её и нажмите «Да». Если биндер работает, нажмите «Нет».", "Обновление", "YesNo Icon! Default2")
                    if answer != "Yes"
                        return
                    if ProcessWaitClose(pid, 5) {
                        MsgBox("Биндер всё ещё работает. Файл не заменён. Резервная копия: " A_ScriptFullPath, "Обновление", "Icon!")
                        return
                    }
                    break
                }
                Sleep(250)
            }
        } catch {
            ; Never overwrite a running script if monitoring itself failed.
            if IsSet(pid) && pid && ProcessExist(pid)
                return
        }
        if !FileExist(marker) {
            try FileDelete(A_ScriptFullPath)
            return
        }
        try {
            FileCopy(A_ScriptFullPath, path, true)
            FileDelete(marker)
            Run(command)
            MsgBox("Обновление не запустилось. Восстановлена предыдущая версия.", "Обновление", "Icon!")
        } catch as err {
            MsgBox("Не удалось перезапустить биндер. Резервная копия: " A_ScriptFullPath "`n" err.Message, "Обновление", "Iconx")
        }
    }

    static Finish() {
        global APP_VERSION
        marker := A_ScriptFullPath ".update"
        try {
            if FileExist(marker) && Trim(FileRead(marker, "UTF-8")) = "v" APP_VERSION
                FileDelete(marker)
        }
    }

    static CompareVersions(a, b) {
        if !RegExMatch(a, "^v(\d+)\.(\d+)\.(\d+)$", &left)
            throw Error("Некорректная версия релиза: " a)
        if !RegExMatch(b, "^v(\d+)\.(\d+)\.(\d+)$", &right)
            throw Error("Некорректная версия релиза: " b)
        loop 3 {
            if Integer(left[A_Index]) != Integer(right[A_Index])
                return Integer(left[A_Index]) > Integer(right[A_Index]) ? 1 : -1
        }
        return 0
    }

    static IsNewer(tag) {
        global APP_VERSION
        return this.CompareVersions(tag, "v" APP_VERSION) > 0
    }

    static TagFromReleaseUrl(url) {
        if !RegExMatch(url, "^https://github\.com/StickyEwoks/AdminBinder/releases/tag/(v\d+\.\d+\.\d+)$", &m)
            throw Error("Не удалось определить версию последнего релиза")
        return m[1]
    }

    static FormatChanges(releases, latestTag, complete := true) {
        global APP_VERSION
        selected := [], seen := Map()
        for release in releases {
            if !(release is Map) || release.Get("draft", false) || release.Get("prerelease", false)
                continue
            tag := release.Get("tag_name", "")
            if !RegExMatch(tag, "^v\d+\.\d+\.\d+$") || seen.Has(tag)
                continue
            seen[tag] := true
            if this.CompareVersions(tag, "v" APP_VERSION) <= 0 || this.CompareVersions(tag, latestTag) > 0
                continue
            pos := selected.Length + 1
            while pos > 1 && this.CompareVersions(selected[pos - 1].Get("tag_name"), tag) > 0
                pos -= 1
            selected.InsertAt(pos, release)
        }
        lines := []
        for release in selected {
            body := release.Get("body", "")
            for raw in StrSplit(StrReplace(body, "`r"), "`n") {
                line := Trim(raw)
                if line = "" || RegExMatch(line, "^#{1,6}\s") || RegExMatch(line, "^\*\*Full Changelog\*\*")
                    continue
                line := RegExReplace(line, "^(?:[-*+]|\d+[.)])\s+")
                if line != ""
                    lines.Push("• " line)
            }
        }
        out := complete ? "" : "Не удалось загрузить весь список релизов. Ниже - доступные изменения.`r`n`r`n"
        if !lines.Length
            return out "Описание изменений не опубликовано."
        for i, line in lines
            out .= (i = 1 ? "" : "`r`n") line
        return out
    }

    static checking := false

    static Request(req, url) {
        req.Open("GET", url, true)
        req.SetRequestHeader("User-Agent", "MJBinder")
        if InStr(url, "https://api.github.com/")
            req.SetRequestHeader("Accept", "application/vnd.github+json")
        req.Send()
        ; Yield to hotkeys, GUI events and timers while WinHTTP waits.
        started := A_TickCount
        while !req.WaitForResponse(0) {
            if A_TickCount - started >= 60000 {
                req.Abort()
                throw Error("Истекло время ожидания ответа GitHub")
            }
            Sleep(50)
        }
    }

    static FetchChanges(req, latestRelease, latestTag) {
        releases := [], complete := true, page := 1
        loop {
            try {
                this.Request(req, "https://api.github.com/repos/StickyEwoks/AdminBinder/releases?per_page=100&page=" page)
                if req.Status != 200
                    throw Error("Не удалось получить список релизов")
                batch := Json.Parse(req.ResponseText)
                if !(batch is Array)
                    throw Error("Некорректный список релизов")
                for release in batch
                    releases.Push(release)
                if batch.Length < 100
                    break
                page += 1
            } catch {
                complete := false
                break
            }
        }
        releases.Push(latestRelease)
        return this.FormatChanges(releases, latestTag, complete)
    }

    static Check(startup := false) {
        global APP_VERSION
        if A_IsCompiled {
            if !startup
                MsgBox("Обновление доступно только для MJBinder.ahk.", "Обновление")
            return
        }
        if this.checking
            return
        this.checking := true
        try {
            release := 0
            req := ComObject("WinHttp.WinHttpRequest.5.1")
            req.SetTimeouts(startup ? 3000 : 5000, startup ? 3000 : 5000, startup ? 5000 : 15000, startup ? 5000 : 15000)
            this.Request(req, "https://api.github.com/repos/StickyEwoks/AdminBinder/releases/latest")
            if req.Status = 200 {
                release := Json.Parse(req.ResponseText)
                tag := release.Get("tag_name", "")
                url := ""
                for asset in release.Get("assets", []) {
                    if asset.Get("name", "") = "MJBinder.ahk"
                        url := asset.Get("browser_download_url", "")
                }
            } else {
                if startup
                    return
                apiStatus := req.Status
                this.Request(req, "https://github.com/StickyEwoks/AdminBinder/releases/latest")
                if req.Status != 200
                    throw Error("GitHub API вернул код " apiStatus ", страница релиза - " req.Status)
                tag := this.TagFromReleaseUrl(req.Option(1))
                url := "https://github.com/StickyEwoks/AdminBinder/releases/download/" tag "/MJBinder.ahk"
                release := Map("tag_name", tag, "body", "")
            }
            if !this.IsNewer(tag) {
                if !startup
                    this.ShowNotice()
                return
            }
            expected := "https://github.com/StickyEwoks/AdminBinder/releases/download/" tag "/MJBinder.ahk"
            if url != expected
                throw Error("В релизе " tag " нет файла MJBinder.ahk")
            this.ShowNotice(tag, url, this.FetchChanges(req, release, tag))
        } catch as err {
            if !startup
                MsgBox("Не удалось проверить обновление: " err.Message, "Обновление", "Iconx")
        } finally {
            this.checking := false
        }
    }

    static BackupSettings() {
        root := DATA_DIR "\backups"
        DirCreate(root)
        dest := root "\" A_Now "-" A_TickCount
        stage := dest ".partial"
        if DirExist(stage) || DirExist(dest)
            throw Error("Папка резервной копии уже существует")
        try {
            DirCreate(stage)
            loop files DATA_DIR "\*", "F" {
                if A_LoopFileExt = "ini" || A_LoopFileExt = "txt"
                    FileCopy(A_LoopFileFullPath, stage "\" A_LoopFileName)
            }
            if DirExist(DATA_DIR "\icons") {
                DirCreate(stage "\icons")
                loop files DATA_DIR "\icons\*.png", "F"
                    FileCopy(A_LoopFileFullPath, stage "\icons\" A_LoopFileName)
            }
            DirMove(stage, dest)
        } catch as err {
            try this.RemoveBackup(stage)
            throw err
        }
        try this.PruneBackups(root, dest)
        return dest
    }

    static PruneBackups(root, current) {
        if InStr(FileExist(root), "L")
            return
        names := ""
        loop files root "\*", "D" {
            if A_LoopFileFullPath != current && RegExMatch(A_LoopFileName, "^\d{14}-\d+$") && !InStr(A_LoopFileAttrib, "L")
                names .= A_LoopFileName Chr(10)
        }
        ; Keep the current copy even if the system clock moved backwards.
        for i, name in StrSplit(Sort(RTrim(names, Chr(10)), "R"), Chr(10))
            if i > 4
                try this.RemoveBackup(root "\" name)
    }

    static RemoveBackup(dir) {
        ; Never recurse into junctions or remove unrelated files.
        if InStr(FileExist(dir), "L") || InStr(FileExist(dir "\icons"), "L")
            return
        loop files dir "\*", "FD" {
            if InStr(A_LoopFileAttrib, "L") || (InStr(A_LoopFileAttrib, "D")
                ? A_LoopFileName != "icons" : !RegExMatch(A_LoopFileName, "i)\.(ini|txt)$"))
                return
        }
        if DirExist(dir "\icons") {
            loop files dir "\icons\*", "FD" {
                if RegExMatch(A_LoopFileAttrib, "[LD]") || A_LoopFileExt != "png"
                    return
            }
            loop files dir "\icons\*.png", "F"
                FileDelete(A_LoopFileFullPath)
            DirDelete(dir "\icons")
        }
        loop files dir "\*", "F"
            FileDelete(A_LoopFileFullPath)
        DirDelete(dir)
    }

    static Install(tag, url) {
        if !this.currentGui
            return
        this.CloseCurrent()
        temp := A_ScriptFullPath "." DllCall("GetCurrentProcessId") ".download"
        try {
            Download(url, temp)
            downloaded := FileRead(temp, "UTF-8")
            if !InStr(downloaded, "#Requires AutoHotkey v2.0") || !InStr(downloaded, 'APP_VERSION := "' SubStr(tag, 2) '"')
                throw Error("Загруженный файл не соответствует версии " tag)
            this.Validate(temp)
            if !TrgStore.Save()
                throw Error("Не удалось сохранить пользовательские триггеры перед обновлением")
            if MyBinds.dirty && !MyBinds.Save(false)
                throw Error("Не удалось сохранить макросы перед обновлением")
            this.BackupSettings()
            FileCopy(A_ScriptFullPath, A_ScriptFullPath ".bak", true)
            WriteTextFile(A_ScriptFullPath ".update", tag, "UTF-8-RAW")
            try {
                FileMove(temp, A_ScriptFullPath, true)
                Run('"' A_AhkPath '" "' A_ScriptFullPath '.bak" --watch-update ' DllCall("GetCurrentProcessId"))
            } catch as err {
                if !FileExist(temp)
                    FileCopy(A_ScriptFullPath ".bak", A_ScriptFullPath, true)
                try FileDelete(A_ScriptFullPath ".update")
                throw err
            }
            ExitApp()
        } catch as err {
            MsgBox("Не удалось обновить биндер: " err.Message, "Обновление", "Iconx")
        } finally {
            if FileExist(temp)
                try FileDelete(temp)
        }
    }
}

class AdminNotice {
    static g := 0, restarting := false, startup := true, checkedPid := 0

    ; Query the process token, not the name of its Windows account or window title.
    static IsElevated(pid) {
        if !pid
            return false
        proc := DllCall("kernel32\OpenProcess", "UInt", 0x1000, "Int", false, "UInt", pid, "Ptr")
        if !proc
            return false
        token := 0
        try {
            if !DllCall("advapi32\OpenProcessToken", "Ptr", proc, "UInt", 0x8, "Ptr*", &token, "Int")
                return false
            elevated := 0, size := 0
            return DllCall("advapi32\GetTokenInformation", "Ptr", token, "Int", 20,
                "UInt*", &elevated, "UInt", 4, "UInt*", &size, "Int") && elevated != 0
        } finally {
            if token
                DllCall("kernel32\CloseHandle", "Ptr", token)
            DllCall("kernel32\CloseHandle", "Ptr", proc)
        }
    }

    static Start() {
        this.checkedPid := ProcessExist("GTA5.exe")
        if !A_IsAdmin && this.IsElevated(this.checkedPid)
            this.Show()
        else
            this.ContinueStartup()
    }

    static ContinueStartup() {
        if !this.startup
            return
        this.startup := false
        FirstRun.Show()
        if !FirstRun.g
            Updater.StartCheck()
    }

    static Show() {
        if this.g
            return
        g := Gui("-Caption +Border +Owner" Settings.g.Hwnd)
        this.g := g
        g.BackColor := UI.BG
        g.MarginX := 0, g.MarginY := 0
        W := 700, H := 294
        card := g.Add("Text", Format("x12 y12 w{} h{} +0xE", W - 24, H - 24), "")
        Gfx.SetImage(card, Gfx.CardBitmap(W - 24, H - 24, "", ""))
        UI.ToBack(card)
        badge := g.Add("Text", "x26 y26 w40 h40 +0xE", "")
        Gfx.SetImage(badge, Gfx.DialogBadgeBitmap(40, 40, "shield"))
        UI.Label(g, 78, 28, 520, 36, "Права администратора", Th.s.hi, "s14 bold", Th.s.card)
        UI.Btn(g, W - 54, 28, 28, 28, "", () => AdminNotice.Close(), "ghost", Th.c.card, "close")
        UI.Label(g, 26, 78, 648, 32, "GTA запущена от имени администратора", Th.s.hi, "s16 bold", Th.s.card)
        UI.Label(g, 26, 116, 648, 48, "Биндер запущен без прав администратора. Из-за этого триггеры и горячие клавиши в игре могут не работать.", Th.s.dim, "s10 norm", Th.s.card)
        UI.Label(g, 26, 168, 648, 44, "Для корректной работы перезапустите биндер с такими же правами. Windows запросит подтверждение.", Th.s.dim, "s10 norm", Th.s.card)
        UI.Btn(g, 26, 228, 230, 40, "Позже", () => AdminNotice.Close(), "g", Th.c.card)
        UI.Btn(g, 264, 228, 410, 40, "Перезапустить от администратора", () => AdminNotice.Restart(), "io", Th.c.card)
        UI.ApplyZ(g)
        UI.ShowDialog(this, W, H)
    }

    static Close() {
        if !this.g || this.restarting
            return
        g := this.g
        this.g := 0
        UI.CloseDialog(g)
        this.ContinueStartup()
    }

    static Restart() {
        if this.restarting
            return
        this.restarting := true
        try {
            ; /restart allows the elevated instance to replace this instance of the same script.
            cmd := A_IsCompiled ? ('"' A_ScriptFullPath '" /restart') : ('"' A_AhkPath '" /restart "' A_ScriptFullPath '"')
            Run("*RunAs " cmd, A_ScriptDir)
        } catch {
            this.restarting := false
            Toast("Не удалось перезапустить биндер от имени администратора. Можно продолжить без перезапуска.")
            return
        }
        ExitApp()
    }
}

class Th {
    static c := {}, s := {}
    static accentBorder := 0, id := "majestic", dark := true, border := 0x404040
    static Defs := []

    static __New() {
        this.Use(this.Builtin()[1])
    }

    static Builtin() {
        return [
            {id: "majestic", name: "Majestic", kind: "dark", bg: 0x101012, acc: 0xE81C5A
                , side: 0x151517, bar: 0x19191C, card: 0x1E1E21},
            {id: "graphite", name: "Графит", kind: "dark", bg: 0x1E1E1E, acc: 0x4F8CFF},
            {id: "midnight", name: "Полночь", kind: "dark", bg: 0x0F1226, acc: 0x8B93FF},
            {id: "emerald", name: "Изумруд", kind: "dark", bg: 0x0C1F1B, acc: 0x34D399},
            {id: "ocean", name: "Океан", kind: "dark", bg: 0x0A1D25, acc: 0x2DD4BF},
            {id: "sunset", name: "Закат", kind: "dark", bg: 0x1F1610, acc: 0xFB923C},
            {id: "sakura", name: "Сакура", kind: "dark", bg: 0x1F121C, acc: 0xF472B6},
            {id: "contrast", name: "Контраст", kind: "dark", bg: 0x000000, acc: 0xFACC15, hc: true},
            {id: "snow", name: "Снег", kind: "light", bg: 0xF3F4F6, acc: 0x3B82F6},
            {id: "lavender", name: "Лаванда", kind: "light", bg: 0xF1ECFA, acc: 0x8B5CF6},
            {id: "neon", name: "Неон", kind: "dark", bg: 0x0C0714, acc: 0xFF3DDB},
            {id: "cyber", name: "Киберпанк", kind: "dark", bg: 0x0A0B1A, acc: 0x00E5FF},
            {id: "matrix", name: "Матрица", kind: "dark", bg: 0x020B05, acc: 0x22FF66},
            {id: "dracula", name: "Дракула", kind: "dark", bg: 0x21222C, acc: 0xBD93F9},
            {id: "nord", name: "Норд", kind: "dark", bg: 0x242933, acc: 0x88C0D0},
            {id: "arctic", name: "Арктика", kind: "dark", bg: 0x0A1624, acc: 0x38BDF8},
            {id: "forest", name: "Лес", kind: "dark", bg: 0x0E1A12, acc: 0x84CC16},
            {id: "cherry", name: "Вишня", kind: "dark", bg: 0x1C0C12, acc: 0xF43F5E},
            {id: "lava", name: "Лава", kind: "dark", bg: 0x180908, acc: 0xFF5A1F},
            {id: "coffee", name: "Кофе", kind: "dark", bg: 0x191310, acc: 0xD4A373},
            {id: "gold", name: "Золото", kind: "dark", bg: 0x120F08, acc: 0xFBBF24},
            {id: "violet", name: "Фиалка", kind: "dark", bg: 0x150C24, acc: 0xA855F7},
            {id: "mint", name: "Мята", kind: "light", bg: 0xEAF7F1, acc: 0x10B981},
            {id: "peach", name: "Персик", kind: "light", bg: 0xFFF1E8, acc: 0xF97316},
            {id: "sky", name: "Небо", kind: "light", bg: 0xE8F2FC, acc: 0x0EA5E9},
            {id: "rose", name: "Роза", kind: "light", bg: 0xFCEDF1, acc: 0xE11D6A}
        ]
    }

    static Mix(a, b, t) {
        r := Round(((a >> 16) & 255) * (1 - t) + ((b >> 16) & 255) * t)
        g := Round(((a >> 8) & 255) * (1 - t) + ((b >> 8) & 255) * t)
        bl := Round((a & 255) * (1 - t) + (b & 255) * t)
        return (r << 16) | (g << 8) | bl
    }

    static Lum(a) => (0.299 * ((a >> 16) & 255) + 0.587 * ((a >> 8) & 255) + 0.114 * (a & 255)) / 255

    static OvKeys := ["side", "card", "bar"]

    static Pal(d) {
        p := this.PalBase(d)
        for k in this.OvKeys {
            if d.HasProp(k) && IsInteger(d.%k%)
                p.%k% := d.%k%
        }
        return p
    }

    static PalBase(d) {
        bg := d.bg, acc := d.acc
        W := 0xFFFFFF, K := 0x000000
        onacc := (this.Lum(acc) > 0.55) ? 0x0B1220 : 0xFFFFFF
        if d.kind = "light" {
            return {bg: bg, side: this.Mix(bg, K, 0.035), bar: this.Mix(bg, W, 0.55), card: 0xFFFFFF
                , field: this.Mix(bg, K, 0.02), line: this.Mix(bg, K, 0.10), line2: this.Mix(bg, K, 0.17)
                , line0: this.Mix(bg, K, 0.08), hov: this.Mix(bg, K, 0.05), hov2: this.Mix(bg, K, 0.12)
                , sel: this.Mix(W, acc, 0.16), selB: this.Mix(W, acc, 0.14), selBH: this.Mix(W, acc, 0.20)
                , selC: this.Mix(W, acc, 0.10), acc: acc, accH: this.Mix(acc, W, 0.15), accL: this.Mix(acc, K, 0.18)
                , accD: this.Mix(acc, K, 0.06), accDH: this.Mix(acc, W, 0.10), txt: 0x1F2430, hi: 0x0F172A
                , txt2: 0x334155, dimL: 0x64748B, dim: 0x6B7280, dim2: 0x7C8596, onacc: onacc, logo: 0x475569}
        }
        p := {bg: bg, side: this.Mix(bg, K, 0.20), bar: this.Mix(bg, K, 0.13), card: this.Mix(bg, W, 0.035)
            , field: this.Mix(bg, W, 0.058), line: this.Mix(bg, W, 0.093), line2: this.Mix(bg, W, 0.125)
            , line0: this.Mix(bg, W, 0.053), hov: this.Mix(bg, W, 0.018), hov2: this.Mix(bg, W, 0.173)
            , sel: this.Mix(bg, acc, 0.25), selB: this.Mix(bg, acc, 0.20), selBH: this.Mix(bg, acc, 0.23)
            , selC: this.Mix(this.Mix(bg, K, 0.20), acc, 0.17), acc: acc, accH: this.Mix(acc, W, 0.18)
            , accL: this.Mix(acc, W, 0.25), accD: this.Mix(acc, K, 0.22), accDH: this.Mix(acc, K, 0.08)
            , txt: 0xF3F3F5, hi: 0xFFFFFF, txt2: 0xE0E0E0, dimL: 0xB4B4BC, dim: 0x9A9AA3, dim2: 0x8A8A95
            , onacc: onacc, logo: 0xD9D9D9}
        if d.HasProp("hc") && d.hc {
            p.side := 0x050505, p.bar := 0x050505, p.card := 0x0C0C0C, p.field := 0x161616
            p.line := 0x5A5A5A, p.line2 := 0x7A7A7A, p.line0 := 0x333333, p.hov := 0x1A1A1A, p.hov2 := 0x3A3A3A
            p.sel := 0x2E2800, p.selB := 0x2E2800, p.selBH := 0x3F3600, p.selC := 0x241F00
            p.dimL := 0xDDDDDD, p.dim := 0xC8C8C8, p.dim2 := 0xA8A8A8
        }
        if (d.HasProp("id") && d.id = "majestic") || (bg = 0x101012 && acc = 0xE81C5A && !(d.HasProp("hc") && d.hc)) {
            p.field := 0x161619, p.line := 0x303034, p.line2 := 0x35353B
            p.sel := 0x302027, p.selB := 0x38222D, p.hov2 := 0x484850, p.dim := 0xA1A1AB, p.hi := 0xF6F6F8
        }
        return p
    }

    static Argb(p) {
        o := {}
        for k, v in p.OwnProps()
            o.%k% := 0xFF000000 | v
        return o
    }

    static Use(d) {
        p := this.Pal(d)
        p.hoverFill := this.Mix(p.field, p.acc, 0.21)
        p.hoverSelected := this.Mix(p.sel, p.acc, 0.20)
        a := {}, t := {}
        for k, v in p.OwnProps() {
            a.%k% := 0xFF000000 | v
            t.%k% := Format("{:06X}", v)
        }
        this.c := a
        this.s := t
        this.id := d.id
        this.dark := (d.kind != "light")
        this.accentBorder := ((p.acc & 255) << 16) | (p.acc & 0xFF00) | ((p.acc >> 16) & 255)
        v := p.line2
        this.border := ((v & 0xFF) << 16) | (v & 0xFF00) | ((v >> 16) & 0xFF)
    }

    static ParseDef(id, raw) {
        f := StrSplit(raw, "|")
        if f.Length < 4 || !this.IsHex(f[3]) || !this.IsHex(f[4])
            return 0
        d := {id: id, name: f[1], kind: (f[2] = "light") ? "light" : "dark"
            , bg: Integer("0x" f[3]), acc: Integer("0x" f[4])}
        if f.Has(8) && f[8] = "hc"
            d.hc := true
        if f.Has(9) && f[9] != ""
            d.previousTheme := f[9]
        for i, k in this.OvKeys {
            v := f.Has(4 + i) ? f[4 + i] : ""
            d.%k% := this.IsHex(v) ? Integer("0x" v) : ""
        }
        return d
    }

    static Enc(d) {
        out := Format("{}|{}|{:06X}|{:06X}", StrReplace(d.name, "|", "/"), d.kind, d.bg, d.acc)
        for k in this.OvKeys
            out .= "|" ((d.HasProp(k) && IsInteger(d.%k%)) ? Format("{:06X}", d.%k%) : "")
        if (d.HasProp("hc") && d.hc) || d.HasProp("previousTheme")
            out .= (d.HasProp("hc") && d.hc) ? "|hc" : "|"
        if d.HasProp("previousTheme")
            out .= "|" d.previousTheme
        return out
    }

    static LoadSection(sec) {
        out := []
        raw := ""
        try raw := IniRead(INI_FILE, sec)
        for ln in StrSplit(raw, "`n", "`r") {
            p := InStr(ln, "=")
            if !p
                continue
            d := this.ParseDef(SubStr(ln, 1, p - 1), SubStr(ln, p + 1))
            if d
                out.Push(d)
        }
        return out
    }

    static LoadCustom() {
        out := this.LoadSection("Themes")
        for d in out
            d.custom := true
        return out
    }

    static IsHex(v) => RegExMatch(v, "^[0-9A-Fa-f]{6}$") ? true : false

    static All() {
        list := this.Builtin()
        edits := Map()
        for e in this.LoadSection("ThemeEdits")
            edits[e.id] := e
        for i, d in list {
            d.stock := true
            if !edits.Has(d.id)
                continue
            e := edits[d.id]
            e.stock := true
            e.edited := true
            if d.HasProp("hc") && d.hc
                e.hc := true
            list[i] := e
        }
        for d in this.LoadCustom()
            list.Push(d)
        return list
    }

    static Find(id) {
        for d in this.All() {
            if d.id = id
                return d
        }
        return 0
    }

    static IsBuiltinId(id) {
        for d in this.Builtin() {
            if d.id = id
                return true
        }
        return false
    }

    static Save(d) {
        DirCreate(DATA_DIR)
        return SaveOption(this.Enc(d), this.IsBuiltinId(d.id) ? "ThemeEdits" : "Themes", d.id, "тему")
    }

    static ResetEdit(id) {
        try IniDelete(INI_FILE, "ThemeEdits", id)
        catch as err
            return SaveError("сброс темы", err)
        return true
    }

    static Load() {
        want := IniRead(INI_FILE, "App", "Theme", "majestic")
        this.Defs := this.All()
        for d in this.Defs {
            if d.id = want {
                this.Use(d)
                return
            }
        }
        this.Use(this.Defs[1])
    }

    static TakeReopen() {
        page := IniRead(INI_FILE, "App", "Reopen", "")
        if page != ""
            try IniDelete(INI_FILE, "App", "Reopen")
        return page
    }

    static Choose(id) {
        if !this.busy && id = this.id
            return
        d := this.Find(id)
        if !d
            return
        if d.HasProp("previousTheme") && id != this.id && d.previousTheme != this.id {
            d.previousTheme := this.id
            if !this.Save(d)
                return
        }
        SetTimer(() => Th.Activate(d), -1)
    }

    static Reapply(id) {
        d := this.Find(id)
        if !d
            return
        SetTimer(() => Th.Activate(d), -1)
    }

    static Activate(d, msg := "") {

        if this.busy {
            this.pend := d
            return
        }
        this.busy := true
        a := 0, b := 0, scheduled := false

        Settings.Freeze()
        try {
            DirCreate(DATA_DIR)
            if !SaveOption(d.id, "App", "Theme", "тему")
                return
            this.Use(d)
            this.Defs := this.All()
            a := Settings.ReskinPrep("themes")
            b := Overlay.RecolorPrep()
            dur := Motion.Duration("Themes", 160)
            if dur && ((a && a.vis) || (b && b.vis)) {
                alpha := Overlay.OpacityAlpha()
                Motion.Run("theme", dur, e => Th.Fade(a, b, alpha, e),
                    (*) => Th.Finish(a, b, d, msg))
                scheduled := true
            }
        } finally {
            if !scheduled
                this.Finish(a, b, d, msg)
        }
    }

    static Finish(a, b, d, msg) {
        try {
            Settings.ReskinDone(a)
            Overlay.RecolorDone(b)
        } finally {
            this.busy := false
            if !a && Settings.CanPaint()
                try Settings.ResumeTimers()
        }
        if !a && !b
            return
        if this.pend {
            n := this.pend
            this.pend := 0
            if n.id != this.id {
                SetTimer(() => Th.Activate(n, msg), -1)
                return
            }
        }
        Toast(msg != "" ? msg : "Тема «" d.name "» применена")
    }

    static busy := false, pend := 0

    static Fade(a, b, overlayAlpha, e) {
        if a && a.vis
            UI.Alpha(a.ng, Round(255 * e))
        if b && b.vis {
            UI.Alpha(b.ng, Round(overlayAlpha * e))
            UI.Alpha(b.old, Round(overlayAlpha * (1 - e)))
        }
    }

    static AddCustom(name, kind, bg, acc, side := "", card := "", bar := "") {
        id := "u" A_TickCount
        if !this.Save({id: id, name: name, kind: kind, bg: bg, acc: acc, side: side, card: card, bar: bar})
            return ""
        return id
    }

    static DelCustom(id) {
        try IniDelete(INI_FILE, "Themes", id)
        catch as err
            return SaveError("удаление темы", err)
        if this.id = id
            this.Reapply("majestic")
    }
}

class Json {
    static Parse(s) {
        p := 1
        v := this.Val(s, &p)
        this.Ws(s, &p)
        if p <= StrLen(s)
            throw Error("JSON: лишние данные после документа")
        return v
    }

    static Ws(s, &p) {
        n := StrLen(s)
        while p <= n && InStr(" `t`r`n", SubStr(s, p, 1))
            p += 1
    }

    static Val(s, &p) {
        this.Ws(s, &p)
        c := SubStr(s, p, 1)
        if c = "{" {
            m := Map()
            p += 1
            this.Ws(s, &p)
            if SubStr(s, p, 1) = "}" {
                p += 1
                return m
            }
            loop {
                this.Ws(s, &p)
                k := this.Str(s, &p)
                this.Ws(s, &p)
                if SubStr(s, p, 1) != ":"
                    throw Error("JSON: ожидалось «:»")
                p += 1
                m[k] := this.Val(s, &p)
                this.Ws(s, &p)
                d := SubStr(s, p, 1)
                p += 1
                if d = "}"
                    return m
                if d != ","
                    throw Error("JSON: ожидалось «,»")
            }
        }
        if c = "[" {
            a := []
            p += 1
            this.Ws(s, &p)
            if SubStr(s, p, 1) = "]" {
                p += 1
                return a
            }
            loop {
                a.Push(this.Val(s, &p))
                this.Ws(s, &p)
                d := SubStr(s, p, 1)
                p += 1
                if d = "]"
                    return a
                if d != ","
                    throw Error("JSON: ожидалось «,»")
            }
        }
        if c = '"'
            return this.Str(s, &p)
        if SubStr(s, p, 4) == "true" {
            p += 4
            return true
        }
        if SubStr(s, p, 5) == "false" {
            p += 5
            return false
        }
        if SubStr(s, p, 4) == "null" {
            p += 4
            return ""
        }
        if RegExMatch(s, "\G-?(?:0|[1-9]\d*)(\.\d+)?([eE][+-]?\d+)?", &m, p) {
            p += m.Len[0]
            return Number(m[0])
        }
        throw Error("JSON: неожиданный символ")
    }

    static Str(s, &p) {
        if SubStr(s, p, 1) != '"'
            throw Error("JSON: ожидалась строка")
        p += 1
        out := ""
        loop {
            q := RegExMatch(s, '["\\]', , p)
            if !q
                throw Error("JSON: строка не закрыта")
            part := SubStr(s, p, q - p)
            if RegExMatch(part, "[\x00-\x1f]")
                throw Error("JSON: управляющий символ в строке")
            out .= part
            ch := SubStr(s, q, 1)
            if ch = '"' {
                p := q + 1
                return out
            }
            e := SubStr(s, q + 1, 1)
            p := q + 2
            if !InStr('"/\bfnrtu', e, true) || e = ""
                throw Error("JSON: неизвестная escape-последовательность")
            switch e {
            case "n":
                out .= "`n"
            case "r":
                out .= "`r"
            case "t":
                out .= "`t"
            case "b":
                out .= "`b"
            case "f":
                out .= "`f"
            case "u":
                if !RegExMatch(SubStr(s, p, 4), "i)^[0-9a-f]{4}$")
                    throw Error("JSON: неверный код символа")
                code := Integer("0x" SubStr(s, p, 4))
                p += 4
                if code = 0 || (code >= 0xDC00 && code <= 0xDFFF)
                    throw Error("JSON: недопустимый код символа")
                if code >= 0xD800 && code <= 0xDBFF {
                    if !RegExMatch(SubStr(s, p, 6), "^\\u[dD][c-fC-F][0-9a-fA-F]{2}$")
                        throw Error("JSON: неполная пара Unicode")
                    lo := Integer("0x" SubStr(s, p + 2, 4))
                    p += 6
                    code := 0x10000 + ((code - 0xD800) << 10) + (lo - 0xDC00)
                }
                out .= Chr(code)
            default:
                out .= e
            }
        }
    }

    static Q(v) {
        v := StrReplace(v, "\", "\\")
        v := StrReplace(v, '"', '\"')
        v := StrReplace(v, "`r", "")
        v := StrReplace(v, "`n", "\n")
        v := StrReplace(v, "`t", "\t")
        while RegExMatch(v, "[\x01-\x1f]", &control)
            v := StrReplace(v, control[0], Format("\u{:04x}", Ord(control[0])))
        return '"' v '"'
    }
}

SaveError(label, err) {
    Toast("Не удалось сохранить " label ": " err.Message, 1800, 0x4D48E5)
    return false
}

ReadSection(path, section) {
    try return IniRead(path, section)
    return ""
}

SaveSettings(write, label := "настройки") {
    try SaveIni(INI_FILE, write, true)
    catch as err
        return SaveError(label, err)
    return true
}

SaveOption(value, section, key, label := "настройки") {
    try IniWrite(value, INI_FILE, section, key)
    catch as err
        return SaveError(label, err)
    return true
}

SaveIni(path, write, preserve := false) {
    ; Timers must not change Settings.ini between copying and replacing it.
    previous := A_IsCritical
    Critical("On")
    temp := path ".tmp"
    try {
        DirCreate(DATA_DIR)
        if FileExist(temp)
            FileDelete(temp)
        if preserve && FileExist(path)
            FileCopy(path, temp)
        write.Call(temp)
        if FileExist(temp)
            FileMove(temp, path, 1)
        else if !preserve && FileExist(path)
            FileDelete(path)
    } finally {
        if FileExist(temp)
            try FileDelete(temp)
        Critical(previous)
    }
}

class Cfg {
    static Gender := 1
    static Dis := ""
    static DisGA := ""
    static DisZGA := ""
    static DisCH := ""
    static X := 0, Y := 0, OverlayHidden := 0, OverlayOpacity := 80
    static Fraction := 7
    static Dimension := 222
    static Fam := 6
    static SetTime := "18 00 00"
    static ZoneMode := 1
    static MenuKey := "Insert"
    static IssueDelay := 3000
    static MaxDelay := 60000

    static ReadDelay(value, label) {
        value := Trim(value)
        if IsInteger(value) && Integer(value) >= 0 && Integer(value) <= this.MaxDelay
            return Integer(value)
        Toast(label " — укажите паузу от 0 до " this.MaxDelay " мс")
        return -1
    }
    static AllWindows := false
    static ScannerKey := "", ScannerFlags := 29
    static ReportKey := "", ReportSpeed := 2, ReportRes := "auto"
    static ClickerEnabled := false, ClickerKey := "XButton1", ClickerInterval := 100, ClickerMode := "hold"
    static Day := 0, Week := 0, Goal := 20
    static Goals := [20, 20, 20, 20, 20, 20, 20]
    static Days := [0, 0, 0, 0, 0, 0, 0]
    static CurDate := "", CurWeek := ""
    static Favs := Map()
    static Commands := []

    static LoginDefs := [
        ["/templeader", "templeader"], ["/gm", "gm"], ["/esp 3", "esp"],
        ["/chide", "chide"], ["/settimelocal", "settime", "/settime"], ["/dl", "dl"],
        ["/setweatherlocal extrasunny", "weather", "/weather"],
        ["/togglesnow 0", "snow", "/snow"], ["/advtoggle 0", "advtoggle", "/advtoggle"]
    ]
    static Login := Map()
    static Keys := Map()
    static LoginHide := Map()
    static LoginCustom := []
    static LoginNext := 1

    static LoginLoad() {
        for d in this.LoginDefs
            this.Login[d[2]] := ReadInt("Login Commands", d[1], 0)
        this.LoginHide := Map()
        raw := ""
        try raw := IniRead(INI_FILE, "Login Hidden")
        for ln in StrSplit(raw, "`n", "`r") {
            p := InStr(ln, "=")
            if p && SubStr(ln, p + 1) = "1"
                this.LoginHide[SubStr(ln, 1, p - 1)] := true
        }
        this.LoginCustom := []
        this.LoginNext := 1
        raw := ""
        try raw := IniRead(INI_FILE, "Login Custom")
        for ln in StrSplit(raw, "`n", "`r") {
            p := InStr(ln, "=")
            if !p
                continue
            id := SubStr(ln, 1, p - 1)
            f := StrSplit(SubStr(ln, p + 1), "|", , 3)
            if !RegExMatch(id, "^c(\d+)$", &m) || f.Length < 3 || Trim(f[3]) = ""
                continue
            this.LoginCustom.Push({id: id, on: (f[1] = "1"), hide: (f[2] = "1"), cmd: Trim(f[3])})
            this.LoginNext := Max(this.LoginNext, Integer(m[1]) + 1)
        }
    }

    static LoginRows(includeHidden := false) {
        rows := []
        for d in this.LoginDefs {
            shown := !this.LoginHide.Has(d[2])
            if shown || includeHidden
                rows.Push({id: d[2], cmd: d[1], label: d.Length > 2 ? d[3] : d[1], custom: false, shown: shown})
        }
        for c in this.LoginCustom {
            if !c.hide || includeHidden
                rows.Push({id: c.id, cmd: c.cmd, label: c.cmd, custom: true, shown: !c.hide})
        }
        return rows
    }

    static LoginSaveLists() => SaveSettings(path => this.WriteLoginLists(path), "команды входа")

    static WriteLoginLists(path) {
        if FileExist(path) && ReadSection(path, "Login Hidden") != ""
            IniDelete(path, "Login Hidden")
        for k, v in this.LoginHide
            IniWrite("1", path, "Login Hidden", k)
        if FileExist(path) && ReadSection(path, "Login Custom") != ""
            IniDelete(path, "Login Custom")
        for c in this.LoginCustom
            IniWrite((c.on ? 1 : 0) "|" (c.hide ? 1 : 0) "|" c.cmd, path, "Login Custom", c.id)
    }


    static Suffix => (this.Gender = 2) ? "а" : ""
    static Radius => (this.ZoneMode = 2) ? 150 : 100

    static Load() {
        DirCreate(DATA_DIR)
        try FileSetAttrib("-H", DATA_DIR)
        this.Gender := (ReadInt("gender", "gender2", 0) = 1) ? 2 : 1
        this.LoginLoad()
        ChatBinds.Load()
        MyBinds.Init()
        loop 17
            this.Keys[A_Index] := LatinKey.Normalize(IniRead(INI_FILE, "Binds", "KEY" A_Index, ""))
        this.Dis := IniRead(INI_FILE, "Discord", "dis", this.Dis)
        this.DisGA := IniRead(INI_FILE, "Discord", "gadis", this.DisGA)
        this.DisZGA := IniRead(INI_FILE, "Discord", "zgadis", this.DisZGA)
        this.DisCH := IniRead(INI_FILE, "Discord", "chdis", this.DisCH)
        this.X := ReadInt("Coords", "X", 0)
        this.Y := ReadInt("Coords", "Y", 0)
        this.OverlayHidden := ReadInt("Overlay", "Hidden", 0) = 1
        this.OverlayOpacity := Min(100, Max(35, Round(ReadInt("Overlay", "Opacity", 80) / 5) * 5))
        this.Fraction := ReadInt("Fraction", "Fraction", 7)
        this.Dimension := ReadInt("Dimension", "Dimension", 222)
        this.Fam := ReadInt("fam", "fam", 6)
        this.SetTime := IniRead(INI_FILE, "Settimelocal", "Settimelocal", "18 00 00")
        this.ZoneMode := ReadInt("Zones", "MODE", 1)
        this.MenuKey := LatinKey.Normalize(IniRead(INI_FILE, "App", "MenuKey", "Insert"))
        this.IssueDelay := Max(0, Min(this.MaxDelay, ReadInt("App", "IssueDelay", 3000)))
        this.AllWindows := ReadInt("App", "AllWindows", 0) = 1
        this.ReportKey := LatinKey.Normalize(IniRead(INI_FILE, "ReportClicker", "Key", ""))
        this.ReportSpeed := Max(1, Min(3, ReadInt("ReportClicker", "Speed", 2)))
        this.ReportRes := IniRead(INI_FILE, "ReportClicker", "Res", "auto")
        if !RegExMatch(this.ReportRes, "^[1-9]\d{2,4}x[1-9]\d{2,4}$")
            this.ReportRes := "auto"
        this.ClickerEnabled := ReadInt("Clicker", "Enabled", 0) = 1
        this.ScannerFlags := ReadInt("Scanner", "Flags", 29) & 31
        this.ScannerKey := LatinKey.Normalize(IniRead(INI_FILE, "Scanner", "Key", ""))
        this.ClickerKey := LatinKey.Normalize(IniRead(INI_FILE, "Clicker", "Key", "XButton1"))
        this.ClickerInterval := Max(10, Min(10000, ReadInt("Clicker", "Interval", 100)))
        this.ClickerMode := IniRead(INI_FILE, "Clicker", "Mode", "hold") = "toggle" ? "toggle" : "hold"
        this.Goal := Max(1, ReadInt("ANS", "Goal", 20))
        loop 7
            this.Goals[A_Index] := Max(0, ReadInt("ANS", "GoalWD" A_Index, this.Goal))
        this.LoadFavs()
        this.LoadRecent()
        this.LoadCounter()
        this.LoadCommands()
    }

    static Save() => SaveIni(INI_FILE, path => this.WriteSettings(path), true)

    static WriteGender(path, value) {
        IniWrite(value = 1 ? 1 : 0, path, "gender", "gender1")
        IniWrite(value = 2 ? 1 : 0, path, "gender", "gender2")
    }

    static WriteLogin(path) {
        for d in this.LoginDefs
            IniWrite(this.Login[d[2]], path, "Login Commands", d[1])
        this.WriteLoginLists(path)
    }

    static WriteSettings(path) {
        this.WriteGender(path, this.Gender)
        this.WriteLogin(path)
        loop 17
            IniWrite(this.Keys.Get(A_Index, ""), path, "Binds", "KEY" A_Index)
        IniWrite(this.Dis, path, "Discord", "dis")
        IniWrite(this.DisGA, path, "Discord", "gadis")
        IniWrite(this.DisZGA, path, "Discord", "zgadis")
        IniWrite(this.DisCH, path, "Discord", "chdis")
        IniWrite(this.X, path, "Coords", "X")
        IniWrite(this.Y, path, "Coords", "Y")
        IniWrite(this.OverlayHidden, path, "Overlay", "Hidden")
        IniWrite(this.OverlayOpacity, path, "Overlay", "Opacity")
        IniWrite(this.Fraction, path, "Fraction", "Fraction")
        IniWrite(this.Dimension, path, "Dimension", "Dimension")
        IniWrite(this.Fam, path, "fam", "fam")
        IniWrite(this.SetTime, path, "Settimelocal", "Settimelocal")
        IniWrite(this.ZoneMode, path, "Zones", "MODE")
        IniWrite(this.MenuKey, path, "App", "MenuKey")
        IniWrite(this.IssueDelay, path, "App", "IssueDelay")
        IniWrite(this.ReportKey, path, "ReportClicker", "Key")
        IniWrite(this.ReportSpeed, path, "ReportClicker", "Speed")
        IniWrite(this.ReportRes, path, "ReportClicker", "Res")
        IniWrite(this.ClickerEnabled ? 1 : 0, path, "Clicker", "Enabled")
        IniWrite(this.ScannerKey, path, "Scanner", "Key")
        IniWrite(this.ScannerFlags, path, "Scanner", "Flags")
        IniWrite(this.ClickerKey, path, "Clicker", "Key")
        IniWrite(this.ClickerInterval, path, "Clicker", "Interval")
        IniWrite(this.ClickerMode, path, "Clicker", "Mode")
        this.WriteCounter(path)
    }

    ; Отчётные сутки начинаются в 00:00 GMT+3 независимо от часового пояса Windows.
    static CounterNow() => DateAdd(A_NowUTC, 3, "Hours")
    static WD(now?) => Mod(FormatTime(now ?? this.CounterNow(), "WDay") + 5, 7) + 1
    static TodayGoal() => this.Goals[this.WD()]
    static WeekGoal() {
        total := 0
        for goal in this.Goals
            total += goal
        return total
    }

    static LoadCounter() {
        now := this.CounterNow()
        today := FormatTime(now, "yyyyMMdd")
        week := FormatTime(now, "YWeek")
        sameWeek := (IniRead(INI_FILE, "ANS", "Week", "") = week)
        savedDate := IniRead(INI_FILE, "ANS", "CurrentDateT", "")
        sameDay := savedDate = today || (sameWeek && savedDate = FormatTime(now, "ddMM"))
        ; A local clock ahead of GMT+3 may already have rolled over to tomorrow.
        tomorrow := DateAdd(today, 1, "Days")
        ahead := !IniRead(INI_FILE, "ANS", "GMT3", 0)
            && (savedDate = SubStr(tomorrow, 1, 8) || savedDate = FormatTime(tomorrow, "ddMM"))
            && IniRead(INI_FILE, "ANS", "Week", "") = FormatTime(tomorrow, "YWeek")
        savedDay := sameDay ? ReadInt("ANS", "DayANS", 0) : 0
        this.Days := [0, 0, 0, 0, 0, 0, 0]
        if sameWeek {
            loop 7
                this.Days[A_Index] := ReadInt("ANS", "WD" A_Index, 0)
        }
        wd := this.WD(now)
        if ahead {
            this.Days[wd] += Max(0, ReadInt("ANS", "DayANS", 0))
            if sameWeek
                this.Days[this.WD(tomorrow)] := 0
        }
        if sameDay
            this.Days[wd] := Max(0, savedDay)
        this.Day := this.Days[wd]
        this.Week := 0
        for count in this.Days
            this.Week += count
        this.CurDate := today
        this.CurWeek := week
        this.SaveCounter()
    }

    static RollDay() {
        now := this.CounterNow()
        today := SubStr(now, 1, 8)
        if today = this.CurDate
            return false
        week := FormatTime(now, "YWeek")
        this.CurDate := today
        if week != this.CurWeek {
            this.CurWeek := week
            this.Week := 0
            this.Days := [0, 0, 0, 0, 0, 0, 0]
        }
        this.Day := this.Days[this.WD(now)]
        return true
    }

    static dateTimer := ObjBindMethod(Cfg, "CheckDate")

    static ClockChanged(event, lParam, msg, *) {
        ; WM_TIMECHANGE or PBT_APMRESUMEAUTOMATIC. Coalesce messages from multiple windows.
        if msg = 0x1E || event = 18
            SetTimer(this.dateTimer, -1)
    }

    static UntilMidnight(now) {
        midnight := DateAdd(SubStr(now, 1, 8), 1, "Days")
        return DateDiff(midnight, now, "Seconds") * 1000
    }

    static CheckDate() {
        SetTimer(this.dateTimer, -this.UntilMidnight(this.CounterNow()))
        if this.RollDay() {
            this.SaveCounter()
            Overlay.Update()
        }
    }

    static SaveCounter() => SaveSettings(path => this.WriteCounter(path), "счётчик")

    static WriteCounter(path) {
        this.RollDay()
        ; Save the old section and the migration marker in the same atomic INI write.
        if !IniRead(path, "ANS", "GMT3", 0) {
            if IniRead(path, "ANS", "CurrentDateT", "") != ""
                IniWrite(IniRead(path, "ANS"), path, "ANS_before_GMT3")
            IniWrite(1, path, "ANS", "GMT3")
        }
        IniWrite(this.CurDate, path, "ANS", "CurrentDateT")
        IniWrite(this.CurWeek, path, "ANS", "Week")
        IniWrite(this.Day, path, "ANS", "DayANS")
        IniWrite(this.Week, path, "ANS", "WeekANS")
        IniWrite(this.Goal, path, "ANS", "Goal")
        loop 7 {
            IniWrite(this.Days[A_Index], path, "ANS", "WD" A_Index)
            IniWrite(this.Goals[A_Index], path, "ANS", "GoalWD" A_Index)
        }
    }

    static LoadCommands() {
        this.Commands := []
        if !FileExist(CMD_FILE)
            return
        for line in StrSplit(FileRead(CMD_FILE, "UTF-8"), "`n", "`r")
            this.Commands.Push(line)
    }

    static SaveCommands(text) {
        DirCreate(DATA_DIR)
        WriteTextFile(CMD_FILE, text)
        this.LoadCommands()
    }

    static CommandsText() {
        text := ""
        for line in this.Commands
            text .= (A_Index > 1 ? "`r`n" : "") line
        return text
    }

    static LoadFavs() {
        this.Favs := Map()
        f := DATA_DIR "\favs.txt"
        if !FileExist(f)
            return
        for line in StrSplit(FileRead(f, "UTF-8"), "`n", "`r") {
            if line != ""
                this.Favs[line] := true
        }
    }

    static SaveFavs() {
        text := ""
        for k, v in this.Favs
            text .= k "`n"
        return this.SaveList("favs.txt", text, "избранное")
    }

    static SaveList(file, text, label) {
        path := DATA_DIR "\" file
        try {
            if text != "" {
                DirCreate(DATA_DIR)
                WriteTextFile(path, text)
            } else if FileExist(path)
                FileDelete(path)
        } catch as err {
            return SaveError(label, err)
        }
        return true
    }

    static IsFav(it) => this.Favs.Has(it.cat "|" it.trig)

    static Recent := []

    static LoadRecent() {
        this.Recent := []
        f := DATA_DIR "\recent.txt"
        if !FileExist(f)
            return
        for line in StrSplit(FileRead(f, "UTF-8"), "`n", "`r") {
            if line != ""
                this.Recent.Push(line)
        }
    }

    static PushRecent(it) {
        k := it.cat "|" it.trig
        for i, v in this.Recent {
            if v = k {
                this.Recent.RemoveAt(i)
                break
            }
        }
        this.Recent.InsertAt(1, k)
        if this.Recent.Length > 40
            this.Recent.Length := 40
        this.SaveRecent()
    }

    static RenameRecent(oldKey, newKey) {
        for i, v in this.Recent {
            if v = oldKey {
                if newKey = ""
                    this.Recent.RemoveAt(i)
                else
                    this.Recent[i] := newKey
                this.SaveRecent()
                return
            }
        }
    }

    static SaveRecent() {
        text := ""
        for v in this.Recent
            text .= v "`n"
        return this.SaveList("recent.txt", text, "недавние триггеры")
    }

    static ToggleFav(it) {
        k := it.cat "|" it.trig
        had := this.Favs.Has(k)
        if had
            this.Favs.Delete(k)
        else
            this.Favs[k] := true
        if this.SaveFavs()
            return true
        if had
            this.Favs[k] := true
        else
            this.Favs.Delete(k)
        return false
    }
}

TextScaleK() {
    try {
        return Max(85, Min(120, Integer(IniRead(INI_FILE, "App", "TextScale", 100)))) / 100
    }
    return 1
}

DefFont() => FileExist(A_WinDir "\Fonts\bahnschrift.ttf") ? "Bahnschrift" : "Segoe UI"

PickFont() {
    try {
        f := Trim(IniRead(INI_FILE, "App", "Font", ""))
        if f != ""
            return f
    }
    return DefFont()
}


; Physical positions on the US keyboard, independent of the active layout.
class LatinKey {
    static rows := Map(0x02, "1234567890-=", 0x10, "QWERTYUIOP[]"
            , 0x1E, "ASDFGHJKL;'``", 0x2B, "\ZXCVBNM,./")

    static Position(sc) {
        for start, row in this.rows
            if sc >= start && sc < start + StrLen(row)
                return SubStr(row, sc - start + 1, 1)
        return ""
    }

    ; Keep readable names in settings. Resolve punctuation only at the AHK boundary.
    static Physical(key) {
        ch := SubStr(key, -1)
        if ch = "" || IsAlnum(ch) || LTrim(key, "$" this.Symbols) != ch
            return key
        for start, row in this.rows
            if pos := InStr(row, ch)
                return SubStr(key, 1, -1) Format("sc{:03X}", start + pos - 1)
        return key
    }

    static Capture(vk, sc) {
        key := this.Position(sc)
        if key != ""
            return key
        if !sc && vk >= 0x41 && vk <= 0x5A
            return Chr(vk)
        name := GetKeyName(Format("vk{:X}sc{:X}", vk, sc))
        if RegExMatch(name, "i)^(L|R)?(Ctrl|Control|Alt|Shift|Win)$")
            return ""
        if name = "" || RegExMatch(name, "[^ -~]")
            return sc ? Format("sc{:03X}", sc) : Format("vk{:02X}", vk)
        return name
    }

    static Symbols := "^!+#"
    static ModNames := Map("^", "Ctrl", "!", "Alt", "+", "Shift", "#", "Win")

    static BaseKey(key) => LTrim(key, this.Symbols)

    static ModSymbol(part) {
        if part = "Control"
            part := "Ctrl"
        for symbol, label in this.ModNames
            if part = label
                return symbol
        return ""
    }

    static Modifiers(mode?) {
        mods := ""
        loop parse this.Symbols {
            symbol := A_LoopField
            label := this.ModNames[symbol]
            if label = "Win" ? (GetKeyState("LWin", mode?) || GetKeyState("RWin", mode?)) : GetKeyState(label, mode?)
                mods .= symbol
        }
        return mods
    }

    static Pretty(key) {
        if key = ""
            return "-"
        baseKey := this.BaseKey(key)
        result := ""
        loop StrLen(key) - StrLen(baseKey)
            result .= this.ModNames[SubStr(key, A_Index, 1)] "+"
        return result baseKey
    }

    ; Ctrl+Shift+F5 → ^+F5 для Hotkey или ^+{F5} для Send.
    static Parse(spec, forSend := false) {
        parts := StrSplit(Trim(spec), "+", " `t")
        if !parts.Length
            return ""
        key := parts.Pop()
        mainMod := this.ModSymbol(key)
        mods := ""
        for part in parts {
            symbol := this.ModSymbol(part)
            if symbol = "" || InStr(mods, symbol) || mainMod = symbol
                return ""
            mods .= symbol
        }
        if mainMod = "#"
            key := "LWin"
        physical := this.Physical(key)
        try name := GetKeyName(physical)
        catch
            return ""
        if key = "" || name = ""
            return ""
        return mods (forSend ? "{" physical "}" : key)
    }

    ; Previously saved bindings and editable key steps only.
    static Normalize(spec) {
        static ru := "ёйцукенгшщзхъфывапролджэячсмитьбю"
        static us := "``QWERTYUIOP[]ASDFGHJKL;'ZXCVBNM,."
        if !RegExMatch(spec, "[^ -~]")
            return spec
        result := ""
        loop parse spec {
            ch := A_LoopField
            if Ord(ch) < 128 {
                result .= ch
                continue
            }
            if pos := InStr(ru, ch) {
                result .= SubStr(us, pos, 1)
                continue
            }
            vk := DllCall("VkKeyScanW", "UShort", Ord(ch), "Short")
            if vk != -1
                result .= this.Position(DllCall("MapVirtualKeyW", "UInt", vk & 255, "UInt", 0))
        }
        return result
    }
}

class UI {
    static BG => Th.s.bg
    static HEAD => Th.s.card
    static FIELD => Th.s.field
    static LINE => Th.s.line
    static DIM => Th.s.dim
    static ACC => Th.s.acc
    static SIDEBG => Th.s.side
    static BAR => Th.s.bar
    static Font := PickFont()

    static dragMap := Map(), btnMap := Map()
    static KeyVals := Map(), KeyHot := Map(), KeyBg := Map(), KeyRight := Map(), KeyCb := Map(), capC := 0
    static ih := 0
    static capKey := ""

    static Frame(g, border := "") {
        if border = ""
            border := Th.border
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", g.Hwnd, "Int", 33, "Int*", 2, "Int", 4)
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", g.Hwnd, "Int", 20, "Int*", (Th.dark ? 1 : 0), "Int", 4)
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", g.Hwnd, "Int", 34, "Int*", border, "Int", 4)
    }

    static Alpha(g, a) {
        DllCall("user32\SetLayeredWindowAttributes", "Ptr", g.Hwnd, "UInt", 0, "UChar", a, "UInt", 2)
    }

    static Font_(g, opts := "s11 norm", color := Th.s.hi) {
        g.SetFont(this.ScaleOpts(opts) " c" color, this.Font)
    }

    static ScaleOpts(opts) {
        k := Gfx.K()
        if Abs(k - 1) < 0.005 || !RegExMatch(opts, "(?<![A-Za-z0-9])s(\d+(?:\.\d+)?)", &m)
            return opts
        return SubStr(opts, 1, m.Pos - 1) "s" Max(8, Round(m[1] * k)) SubStr(opts, m.Pos + m.Len)
    }

    static Label(g, x, y, w, h, text, color := Th.s.hi, opts := "s11 norm", bg := "", snow := true) {
        this.Font_(g, opts, color)
        bg := (bg = "") ? this.BG : bg
        c := g.Add("Text", Format("x{} y{} w{} h{} +0x200 Background{}", x, y, w, h, bg), text)
        if snow && g = Settings.g && (bg = Th.s.card || bg = Th.s.bg || bg = Th.s.bar)
            Winter.AddLabel(c, Integer("0x" color))
        return c
    }

    static backs := [], fronts := []

    static ShowDialog(dlg, w, h, onEscape := 0, owner := 0) {
        if !owner
            owner := Settings.g
        g := dlg.g
        this.Frame(g)
        closeFn := (*) => dlg.Close()
        g.OnEvent("Escape", onEscape ? onEscape : closeFn)
        g.OnEvent("Close", closeFn)
        Hover.Start(g)
        WinGetPos(&sx, &sy, &sw, &sh, "ahk_id " owner.Hwnd)
        sc := A_ScreenDPI / 96
        owner.Opt("+Disabled")
        Motion.Open(g)
        g.Show(Format("w{} h{} x{} y{}", w, h, sx + Round((sw - w * sc) / 2), sy + Round((sh - h * sc) / 2)))
    }

    static CloseDialog(g, refocus := true, owner := 0) {
        if !owner
            owner := Settings.g
        Hover.Stop(g)
        Hover.RemoveGui(g)
        this.Forget(g, false)
        try owner.Opt("-Disabled")
        try Motion.Close(g)
        if refocus
            try WinActivate("ahk_id " owner.Hwnd)
    }

    static Forget(g, detach := true) {
        tabs := [this.InpBg, this.TogVals, this.TogTxt, this.TogHot, this.TogBg, this.TogStyle, this.TogCb
            , this.SegVals, this.SegPos, this.SegLab, this.SegBg, this.Buttons
            , this.KeyVals, this.KeyHot, this.KeyBg, this.KeyRight, this.KeyCb
            , this.dragMap, this.btnMap, this.CardT, this.CardR]
        try {
            for hwnd, ctrl in g {
                Motion.Stop(hwnd)
                ; Detach the last STM_SETIMAGE bitmap from our SS_BITMAP controls.
                if detach && ctrl.Type = "Text" && (DllCall("GetWindowLongPtrW", "Ptr", hwnd, "Int", -16, "Ptr") & 0x1F) = 0xE {
                    Winter.DropImage(hwnd)
                    bitmap := DllCall("SendMessageW", "Ptr", hwnd, "UInt", 0x172, "Ptr", 0, "Ptr", 0, "Ptr")
                    if bitmap
                        DllCall("DeleteObject", "Ptr", bitmap)
                }
                for m in tabs {
                    if m.Has(hwnd)
                        m.Delete(hwnd)
                }
            }
        }
    }

    static ToBack(c) {
        this.backs.Push(c)
    }

    static ToFront(c) {
        this.fronts.Push(c)
    }

    static ApplyZ(controls, skip := 0) {
        ; A new window supplies its GUI, a lazy page only its new controls.
        for i, c in controls {
            if i <= skip
                continue
            h := c.Hwnd
            style := DllCall("GetWindowLongPtrW", "Ptr", h, "Int", -16, "Ptr")
            if !(style & 0x04000000)  ; WS_CLIPSIBLINGS
                DllCall("SetWindowLongPtrW", "Ptr", h, "Int", -16, "Ptr", style | 0x04000000, "Ptr")
        }
        while this.backs.Length {
            c := this.backs.Pop()
            DllCall("SetWindowPos", "Ptr", c.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)
        }
        for c in this.fronts
            DllCall("SetWindowPos", "Ptr", c.Hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)
        this.fronts := []
    }

    static CardT := Map(), CardR := Map()

    static Card(g, x, y, w, h, title := "", right := "", snow := true) {
        c := g.Add("Text", Format("x{} y{} w{} h{} +0xE", x, y, w, h), "")
        this.CardT[c.Hwnd] := title
        if snow && g = Settings.g
            Winter.AddCards(c)
        this.CardR[c.Hwnd] := right
        this.ToBack(c)
        this.CardDraw(c)
        return c
    }

    static CardRight(c, right) {
        if this.CardR.Get(c.Hwnd, "") = right
            return
        this.CardR[c.Hwnd] := right
        this.CardDraw(c)
    }

    static CardDraw(c) {
        c.GetPos(, , &pw, &ph)
        Gfx.SetImage(c, Gfx.CardBitmap(pw, ph, this.CardT[c.Hwnd], this.CardR[c.Hwnd]))
    }

    static InpBg := Map()

    static Input(g, x, y, w, h, val, opts := "", multi := false, bg := Th.c.bg) {
        frame := g.Add("Text", Format("x{} y{} w{} h{} +0xE +0x100", x, y, w, h), "")
        this.InpBg[frame.Hwnd] := bg
        this.Font_(g, "s11 norm")
        pad := 12
        if multi
            ed := g.Add("Edit", Format("x{} y{} w{} h{} Background{} c{} -E0x200 -Border {}"
                , x + pad, y + 10, w - 2 * pad, h - 20, this.FIELD, Th.s.hi, opts), val)
        else {
            ed := g.Add("Edit", Format("x{} y{} w{} r1 Background{} c{} -E0x200 -Border {}"
                , x + pad, y, w - 2 * pad, this.FIELD, Th.s.hi, opts), val)
            ControlGetPos(, &fy, , &fh, frame.Hwnd)
            ControlGetPos(&ex, , &ew, , ed.Hwnd)
            eh := this.TextH(ed) + 2
            DllCall("SetWindowPos", "Ptr", ed.Hwnd, "Ptr", 0, "Int", ex, "Int", fy + (fh - eh) // 2, "Int", ew, "Int", eh, "UInt", 0x14)
        }
        this.ToBack(frame)
        this.ToFront(ed)
        ed.OnEvent("Focus", (*) => UI.InputDraw(frame, true))
        ed.OnEvent("LoseFocus", (*) => UI.InputDraw(frame, false))
        frame.OnEvent("Click", (*) => ed.Focus())
        this.InputDraw(frame, false)
        return {frame: frame, edit: ed}
    }

    static TextH(c) {
        hdc := DllCall("GetDC", "Ptr", c.Hwnd, "Ptr")
        hf := DllCall("SendMessageW", "Ptr", c.Hwnd, "UInt", 0x31, "Ptr", 0, "Ptr", 0, "Ptr")
        old := DllCall("SelectObject", "Ptr", hdc, "Ptr", hf, "Ptr")
        tm := Buffer(80, 0)
        DllCall("GetTextMetricsW", "Ptr", hdc, "Ptr", tm)
        DllCall("SelectObject", "Ptr", hdc, "Ptr", old)
        DllCall("ReleaseDC", "Ptr", c.Hwnd, "Ptr", hdc)
        return NumGet(tm, 0, "Int")
    }

    static InputDraw(frame, focus) {
        frame.GetPos(, , &pw, &ph)
        Motion.Bitmap(frame, Gfx.InputBitmap(pw, ph, focus, this.InpBg.Get(frame.Hwnd, Th.c.bg)))
    }

    static TogVals := Map(), TogTxt := Map(), TogHot := Map(), TogBg := Map(), TogStyle := Map(), TogCb := Map()

    static Toggle(g, x, y, w, h, text, val, bg := Th.c.card, cb := "", style := "") {
        c := g.Add("Text", Format("x{} y{} w{} h{} +0xE +0x100", x, y, w, h), "")
        this.TogVals[c.Hwnd] := val ? 1 : 0
        this.TogTxt[c.Hwnd] := text
        this.TogHot[c.Hwnd] := false
        this.TogBg[c.Hwnd] := bg
        this.TogStyle[c.Hwnd] := style
        if cb
            this.TogCb[c.Hwnd] := cb
        Hover.Add(c, (hot) => UI.TogDraw(c, hot))
        flip := (*) => UI.TogFlip(c)
        c.OnEvent("Click", flip)
        c.OnEvent("DoubleClick", flip)
        this.TogDraw(c)
        return c
    }

    static TogGet(c) => this.TogVals.Get(c.Hwnd, 0)

    static TogSet(c, v) {
        this.TogVals[c.Hwnd] := v ? 1 : 0
        this.TogDraw(c)
        if this.TogCb.Has(c.Hwnd)
            this.TogCb[c.Hwnd].Call()
    }

    static Radio(g, x, y, w, h, text, val, grp, style := "male", bg := Th.c.card) {
        c := g.Add("Text", Format("x{} y{} w{} h{} +0xE +0x100", x, y, w, h), "")
        this.TogVals[c.Hwnd] := val ? 1 : 0
        this.TogTxt[c.Hwnd] := text
        this.TogHot[c.Hwnd] := false
        this.TogBg[c.Hwnd] := bg
        this.TogStyle[c.Hwnd] := style
        grp.Push(c)
        Hover.Add(c, (hot) => UI.TogDraw(c, hot))
        pick := (*) => UI.RadioPick(c, grp)
        c.OnEvent("Click", pick)
        c.OnEvent("DoubleClick", pick)
        this.TogDraw(c)
        return c
    }

    static RadioPick(c, grp) {
        for o in grp {
            this.TogVals[o.Hwnd] := (o.Hwnd = c.Hwnd) ? 1 : 0
            this.TogDraw(o)
        }
    }

    static TogFlip(c) {
        this.TogVals[c.Hwnd] := !this.TogVals[c.Hwnd]
        this.TogDraw(c)
        if this.TogCb.Has(c.Hwnd)
            this.TogCb[c.Hwnd].Call()
    }

    static TogDraw(c, hot := "") {
        if hot != ""
            this.TogHot[c.Hwnd] := hot ? true : false
        c.GetPos(, , &pw, &ph)
        Motion.Bitmap(c, Gfx.TogBitmap(pw, ph, this.TogTxt[c.Hwnd], this.TogVals[c.Hwnd]
            , this.TogHot.Get(c.Hwnd, false), this.TogStyle.Get(c.Hwnd, ""), this.TogBg.Get(c.Hwnd, Th.c.card)), "Switches", 135)
    }

    static SegVals := Map(), SegLab := Map(), SegBg := Map()

    static Seg(g, x, y, w, h, labels, sel, bg := Th.c.card) {
        c := g.Add("Text", Format("x{} y{} w{} h{} +0xE +0x100", x, y, w, h), "")
        this.SegVals[c.Hwnd] := sel
        this.SegLab[c.Hwnd] := labels
        this.SegBg[c.Hwnd] := bg
        Hover.Group(c, () => UI.SegAt(c), () => UI.SegDraw(c))
        pick := (*) => UI.SegClick(c)
        c.OnEvent("Click", pick)
        c.OnEvent("DoubleClick", pick)
        this.SegDraw(c)
        return c
    }

    static SegGet(c) => this.SegVals.Get(c.Hwnd, 1)

    static SegSet(c, v) {
        h := c.Hwnd
        old := this.SegGet(c)
        if old = v
            return
        fromPos := this.SegPos.Get(h, old)
        this.SegVals[c.Hwnd] := v
        dur := DllCall("IsWindowVisible", "Ptr", h) ? Motion.Duration("Switches", 160) : 0
        Motion.Run(h, dur, p => UI.SegFrame(c, fromPos + (v-fromPos)*p),
            replaced => UI.FinishSeg(c, v, replaced))
    }

    static SegPos := Map()
    static FinishSeg(c, v, replaced) {
        if !replaced && this.SegPos.Get(c.Hwnd, 0) != v
            this.SegFrame(c, v)
    }

    static SegFrame(c, pos) {
        this.SegPos[c.Hwnd] := pos
        this.SegDraw(c)
    }

    static SegClick(c) {
        this.SegSet(c, this.SegAt(c))
    }

    static SegAt(c) {
        p := this.CursorIn(c)
        ControlGetPos(, , &pw, , c.Hwnd)
        n := this.SegLab[c.Hwnd].Length
        return Min(n, Max(1, Floor(p[1] / (pw / n)) + 1))
    }

    static SegDraw(c) {
        c.GetPos(, , &pw, &ph)
        Gfx.SetImage(c, Gfx.SegBitmap(pw, ph, this.SegLab[c.Hwnd], this.SegVals[c.Hwnd], this.SegBg[c.Hwnd], Hover.Index(c), this.SegPos.Get(c.Hwnd, this.SegGet(c))))
    }

    static Buttons := Map()

    static Btn(g, x, y, w, h, text, fn, kind := "g", bg := Th.c.bg, icon := "") {
        c := g.Add("Text", Format("x{} y{} w{} h{} +0xE +0x100", x, y, w, h), "")
        this.Buttons[c.Hwnd] := {text: text, icon: icon, kind: kind, hot: false, bg: bg, flash: "", press: 0}
        Hover.Add(c, (hot) => UI.BtnDraw(c, hot))
        go := (*) => fn()
        c.OnEvent("Click", go)
        c.OnEvent("DoubleClick", go)
        this.BtnDraw(c)
        return c
    }

    static BtnDraw(c, hot := "") {
        b := this.Buttons[c.Hwnd]
        if hot != ""
            b.hot := !!hot
        c.GetPos(, , &pw, &ph)
        flash := b.flash != ""
        label := flash ? b.flash : b.text
        icon := flash ? "" : b.icon
        kind := flash ? "ok" : b.kind
        if b.HasProp("shown") && b.shown != label && b.shownKind != kind && Motion.enabled {
            ; Keep one readable caption throughout a status change.
            Motion.Stop(c.Hwnd, true)
            Gfx.SetImage(c, Gfx.BtnBitmap(pw, ph, label, icon, b.shownKind, b.hot, b.bg))
        }
        instant := b.HasProp("shown") && b.shown != label && b.shownKind = kind
        b.shown := label, b.shownKind := kind
        Motion.Bitmap(c, Gfx.BtnBitmap(pw, ph, label, icon, kind, b.hot, b.bg, b.press), "Buttons", instant ? 0 : b.press ? 55 : 100)
    }

    static ReleaseBtn(c, stamp) {
        try {
            b := this.Buttons[c.Hwnd]
            if b.press = stamp {
                b.press := 0
                this.BtnDraw(c)
            }
        }
    }

    static BtnSet(c, text, icon := "", kind := "") {
        b := this.Buttons[c.Hwnd]
        if kind = ""
            kind := b.kind
        if b.text == text && b.icon == icon && b.kind == kind && b.flash = ""
            return
        b.text := text, b.icon := icon, b.kind := kind, b.flash := ""
        this.BtnDraw(c)
    }

    static BtnFlash(c, text, ms := 1500) {
        this.Buttons[c.Hwnd].flash := text
        this.BtnDraw(c)
        SetTimer(() => UI.BtnRestore(c), -ms)
    }

    static BtnRestore(c) {
        try {
            b := this.Buttons[c.Hwnd]
            if b.flash != "" {
                b.flash := ""
                this.BtnDraw(c)
            }
        }
    }

    static WheelSteps(w) {
        delta := (w >> 16) & 0xFFFF
        return (delta >= 0x8000 ? delta - 0x10000 : delta) / 120
    }

    static ScrollList(list, steps, pitch) {
        MouseGetPos(, , , &ctl, 2)
        if !list.cv || ctl != list.cv.Hwnd
            return
        this.ScrollRows(list, steps, pitch)
        return 0
    }

    static ScrollOffset(off, steps, pitch, limit) => Min(Max(off - steps * pitch, 0), limit)

    static ScrollBy(view, field, steps, pitch, limit) {
        off := this.ScrollOffset(view.%field%, steps, pitch * A_ScreenDPI / 96, limit)
        if off = view.%field%
            return false
        view.%field% := off
        return true
    }

    static ScrollRows(list, steps, pitch) {
        if this.ScrollBy(list, "off", steps, pitch, list.st.maxOff)
            list.Draw()
    }

    static HitTest(p, st) {
        for i, r in st.dels {
            if r && p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, "del"]
        }
        for i, r in st.edits {
            if r && p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, "edit"]
        }
        for i, r in st.rects {
            if p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, ""]
        }
        return [0, ""]
    }

    static CursorIn(c) {
        pt := Buffer(8, 0)
        DllCall("GetCursorPos", "Ptr", pt)
        DllCall("ScreenToClient", "Ptr", c.Hwnd, "Ptr", pt)
        return [NumGet(pt, 0, "Int"), NumGet(pt, 4, "Int")]
    }

    static KeyField(g, x, y, w, h, key, bg := Th.c.card, right := true, cb := "", hint := "") {
        c := g.Add("Text", Format("x{} y{} w{} h{} +0xE +0x100", x, y, w, h), "")
        c.keyHint := hint
        this.KeyVals[c.Hwnd] := key
        this.KeyHot[c.Hwnd] := false
        this.KeyBg[c.Hwnd] := bg
        this.KeyRight[c.Hwnd] := right
        if cb
            this.KeyCb[c.Hwnd] := cb
        Hover.Add(c, (hot) => UI.KeyDraw(c, hot))
        go := (*) => UI.KeyCapture(c)
        c.OnEvent("Click", go)
        c.OnEvent("DoubleClick", go)
        this.KeyDraw(c)
        return c
    }

    static KeyDraw(c, hot := "") {
        if hot != ""
            this.KeyHot[c.Hwnd] := hot ? true : false
        key := this.KeyGet(c)
        cap := (this.ih && this.capC = c.Hwnd) ? true : false
        c.GetPos(, , &pw, &ph)
        Gfx.SetImage(c, Gfx.KeyBitmap(pw, ph, (key = "") ? "" : LatinKey.Pretty(key), cap
            , this.KeyHot.Get(c.Hwnd, false), this.KeyBg.Get(c.Hwnd, Th.c.card), this.KeyRight.Get(c.Hwnd, true), c.keyHint))
    }

    static KeyGet(c) => this.KeyVals.Get(c.Hwnd, "")

    static KeySet(c, key) {
        this.KeyVals[c.Hwnd] := key
        this.KeyDraw(c)
    }

    static KeyCapture(c) {
        if this.ih
            return
        this.capC := c.Hwnd
        this.capKey := this.KeyGet(c)
        Clicker.ignoreFirstLeftUp := true
        Suspend(true)
        ih := InputHook("V")
        ih.KeyOpt("{All}", "N")
        ih.KeyOpt("{Backspace}{Delete}", "+S")
        ih.OnKeyDown := (h, vk, sc) => UI.KeyDown(h, vk, sc)
        ih.OnEnd := (h) => UI.KeyEnd(c)
        ih.Timeout := 8
        this.ih := ih
        this.KeyDraw(c)
        ih.Start()
    }

    static KeyDown(h, vk, sc) {
        name := LatinKey.Capture(vk, sc)
        if name = ""
            return
        if name = "Escape" {
            h.Stop()
            return
        }
        mods := LatinKey.Modifiers()
        this.capKey := ((name = "Delete" || name = "Backspace") && mods = "") ? "" : mods name
        h.Stop()
    }

    static KeyEnd(c) {
        Suspend(false)
        this.ih := 0
        new := this.capKey
        old := this.KeyGet(c)
        if new != "" && new != old {
            key := LatinKey.BaseKey(new)
            if RegExMatch(key, "i)^(LButton|RButton|Enter|NumpadEnter)$") {
                Toast("Эту кнопку нельзя назначить на хоткей", 3200, Th.accentBorder)
                new := old
            } else {
                owner := Settings.KeyOwner(new, c)
                if owner != "" {
                    Toast("Клавиша «" LatinKey.Pretty(new) "» уже назначена: " owner, 3200, Th.accentBorder)
                    new := old
                }
            }
        }
        this.KeySet(c, new)
        if new != old && this.KeyCb.Has(c.Hwnd)
            SetTimer(this.KeyCb[c.Hwnd].Bind(c), -1)
    }

    static Drag(ctrl, g, btns := "") {
        this.dragMap[ctrl.Hwnd] := g.Hwnd
        this.btnMap[ctrl.Hwnd] := btns ? btns : []
    }

    static ExportJsonFile(name, title, filter, data, message) {
        Settings.g.Opt("+OwnDialogs")
        f := FileSelect("S16", A_Desktop "\" name ".json", title, filter " (*.json)")
        if f = ""
            return
        if !RegExMatch(f, "i)\.json$") {
            f .= ".json"
            if FileExist(f) && MsgBox("Заменить файл " f "?", title, "YesNo Default2") != "Yes"
                return
        }
        try WriteTextFile(f, data, "UTF-8-RAW")
        catch as err {
            Toast("Не удалось сохранить файл: " err.Message, 3200)
            return
        }
        Toast(message)
    }

    static OnLDown(wParam, lParam, msg, hwnd) {
        focus := DllCall("GetFocus", "Ptr")
        if focus && focus != hwnd {
            edit := GuiCtrlFromHwnd(focus)
            if edit && edit.Type = "Edit" {
                owner := edit.Gui.Hwnd
                ; Empty areas of clickable lists are still part of the list control.
                if edit.HasOwnProp("searchFrame") {
                    if hwnd != edit.searchFrame && (hwnd = owner || DllCall("IsChild", "Ptr", owner, "Ptr", hwnd))
                        DllCall("SetFocus", "Ptr", 0)
                } else if hwnd = owner
                    DllCall("SetFocus", "Ptr", 0)
                else if (target := GuiCtrlFromHwnd(hwnd)) && target.Gui.Hwnd = owner && target.Type = "Text"
                    && (this.CardT.Has(hwnd) || !(DllCall("GetWindowLongW", "Ptr", hwnd, "Int", -16, "Int") & 0x100))
                    DllCall("SetFocus", "Ptr", 0)
            }
        }
        if UI.Buttons.Has(hwnd) && Motion.enabled {
            c := GuiCtrlFromHwnd(hwnd)
            b := UI.Buttons[hwnd]
            b.press := A_TickCount
            UI.BtnDraw(c)
            SetTimer(UI.ReleaseBtn.Bind(UI, c, b.press), -Motion.Duration("Buttons", 80))
        }
        if PgoPage.DismissOutside(hwnd)
            return 0
        if Settings.g && Settings.gridc && Settings.cur = "cheat" && Settings.hsMode = "grid" && hwnd = Settings.gridc.Hwnd {
            if Settings.GridAt() = -1 {
                SetTimer(() => Settings.GridDrag(), -1)
                return 0
            }
        }
        if Settings.g && Settings.bindBar && Settings.cur = "binds" && hwnd = Settings.bindBar.Hwnd {
            SetTimer(() => Settings.BindBarDrag(), -1)
            return 0
        }
        if !UI.dragMap.Has(hwnd)
            return
        x := lParam & 0xFFFF
        for b in UI.btnMap.Get(hwnd, []) {
            ControlGetPos(&bx, , &bw, , b[1].Hwnd)
            if x >= bx && x < bx + bw {
                SetTimer(b[2], -1)
                return
            }
        }
        PostMessage(0xA1, 2, 0, , "ahk_id " UI.dragMap[hwnd])
    }

    static Dark(ctrl) {
        DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.Hwnd, "Str", (Th.dark ? "DarkMode_Explorer" : "Explorer"), "Ptr", 0)
    }
}

class Gfx {
    static tok := 0, fam := 0, sf := 0, cimg := Map()

    static Init() {
        if this.tok
            return true
        si := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
        NumPut("UInt", 1, si)
        tok := 0
        if DllCall("gdiplus\GdiplusStartup", "Ptr*", &tok, "Ptr", si, "Ptr", 0)
            return false
        this.tok := tok
        for name in [UI.Font, "Segoe UI", "Arial"] {
            this.fam := this.OpenFamily(name)
            if this.fam
                break
        }
        tf := 0
        DllCall("gdiplus\GdipStringFormatGetGenericTypographic", "Ptr*", &tf)
        this.sf := tf
        this.fs := this.CalcScale()
        this.us := TextScaleK()
        return true
    }

    static us := 1

    static K() {
        this.Init()
        return this.fs * this.us
    }

    static fs := 1

    static CalcScale() {
        if !this.fam || StrLower(UI.Font) = StrLower(DefFont())
            return 1
        bm := 0, gr := 0
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", 4, "Int", 4, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &bm)
        if !bm
            return 1
        DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bm, "Ptr*", &gr)
        rf := this.OpenFamily(DefFont())
        k := 1
        if gr && rf {
            smp := "Съешь ещё этих мягких французских булок. Abcdefghij Klmnopqrst 0123456789"
            f1 := this.Font(20, 0, rf)
            f2 := this.Font(20, 0, this.fam)
            w1 := this.TextSize(gr, f1, smp)[1]
            w2 := this.TextSize(gr, f2, smp)[1]
            if w2 > 0
                k := Max(0.72, Min(1, w1 / w2))
            DllCall("gdiplus\GdipDeleteFont", "Ptr", f1)
            DllCall("gdiplus\GdipDeleteFont", "Ptr", f2)
        }
        if rf
            DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", rf)
        if gr
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gr)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", bm)
        return k
    }

    static OpenFamily(name) {
        fm := 0
        DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", name, "Ptr", 0, "Ptr*", &fm)
        return fm
    }

    static SetFamily(name) {
        if !this.Init()
            return false
        fm := this.OpenFamily(name)
        if !fm
            return false
        if this.fam
            DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", this.fam)
        this.fam := fm
        this.fs := this.CalcScale()
        return true
    }

    static HasFont(name) {
        if !this.Init() || Trim(name) = ""
            return false
        fm := this.OpenFamily(Trim(name))
        if !fm
            return false
        DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", fm)
        return true
    }

    class Canvas {
        fc := Map()
        s := A_ScreenDPI / 96
        fm => Gfx.F(this, 14)
        fs => Gfx.F(this, 13)
    }

    static Render(w, h, fn, bg := Th.c.bg, direct := false) {
        if !this.Init() || !this.fam
            return 0
        w := Max(1, this.Px(w)), h := Max(1, this.Px(h))
        bmp := 0, gr := 0, hbm := 0
        pixels := 0, dib := 0
        ; Draw large animated frames directly into a top-down Windows bitmap.
        if direct {
            info := Buffer(40, 0)
            NumPut("UInt", 40, "Int", w, "Int", -h, "UShort", 1, "UShort", 32, info)
            dib := DllCall("CreateDIBSection", "Ptr", 0, "Ptr", info, "UInt", 0, "Ptr*", &pixels, "Ptr", 0, "UInt", 0, "Ptr")
        }
        try {
            if DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", w, "Int", h, "Int", dib ? w*4 : 0,
                "Int", 0x22009, "Ptr", pixels, "Ptr*", &bmp)
                return 0
            if DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gr)
                return 0
            cx := this.Canvas()
            cx.gr := gr, cx.w := w, cx.h := h
            try {
                DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gr, "Int", 4)
                DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", gr, "Int", 5)
                DllCall("gdiplus\GdipGraphicsClear", "Ptr", gr, "UInt", bg)
                fn.Call(cx)
            } finally {
                for k, f in cx.fc
                    DllCall("gdiplus\GdipDeleteFont", "Ptr", f)
                DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gr)
            }
            if dib
                hbm := dib
            else
                DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm, "UInt", bg)
        } finally {
            if bmp
                DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
            if dib && !hbm
                DllCall("DeleteObject", "Ptr", dib)
        }
        return hbm
    }

    static Px(n, dpi := A_ScreenDPI) => Round(n * dpi / 96)

    static SetImage(c, hbm, deferPaint := false) {
        if !hbm
            return
        h := c.Hwnd
        try this.DisplayBitmap(h, hbm, deferPaint || Winter.Composes(h))
        finally {
            Winter.DropImage(h)
            ; STM_SETIMAGE may retain a private copy of a bitmap with alpha.
            ; In that case the next swap returns the copy, never our original.
            retained := DllCall("SendMessageW", "Ptr", h, "UInt", 0x173, "Ptr", 0, "Ptr", 0, "Ptr")
            if retained != hbm
                DllCall("DeleteObject", "Ptr", hbm)
        }
    }

    static DisplayBitmap(h, hbm, deferPaint) {
        if !(DllCall("GetWindowLongPtrW", "Ptr", h, "Int", -16, "Ptr") & 0x10000000) {
            old := DllCall("SendMessageW", "Ptr", h, "UInt", 0x172, "Ptr", 0, "Ptr", hbm, "Ptr")
            if old && old != hbm
                DllCall("DeleteObject", "Ptr", old)
            return
        }
        rc := Buffer(16, 0)
        DllCall("GetClientRect", "Ptr", h, "Ptr", rc)
        pw := NumGet(rc, 8, "Int"), ph := NumGet(rc, 12, "Int")
        DllCall("SendMessageW", "Ptr", h, "UInt", 0xB, "Ptr", 0, "Ptr", 0)
        old := DllCall("SendMessageW", "Ptr", h, "UInt", 0x172, "Ptr", 0, "Ptr", hbm, "Ptr")
        DllCall("SendMessageW", "Ptr", h, "UInt", 0xB, "Ptr", 1, "Ptr", 0)
        ; Keep the previous composite visible until the snow timer
        ; presents the new bitmap with flakes. Never blit the bare background.
        if deferPaint {
            DllCall("ValidateRect", "Ptr", h, "Ptr", 0)
            if old && old != hbm
                DllCall("DeleteObject", "Ptr", old)
            return
        }
        hdc := DllCall("GetDC", "Ptr", h, "Ptr")
        mdc := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr")
        prev := DllCall("SelectObject", "Ptr", mdc, "Ptr", hbm, "Ptr")
        DllCall("BitBlt", "Ptr", hdc, "Int", 0, "Int", 0, "Int", pw, "Int", ph, "Ptr", mdc, "Int", 0, "Int", 0, "UInt", 0xCC0020)
        DllCall("SelectObject", "Ptr", mdc, "Ptr", prev)
        DllCall("DeleteDC", "Ptr", mdc)
        DllCall("ReleaseDC", "Ptr", h, "Ptr", hdc)
        if old && old != hbm
            DllCall("DeleteObject", "Ptr", old)
    }

    static RectF(x, y, w, h) {
        b := Buffer(16, 0)
        NumPut("Float", x, "Float", y, "Float", w, "Float", h, b)
        return b
    }

    static Font(px, style := 0, fam := 0) {
        f := 0
        DllCall("gdiplus\GdipCreateFont", "Ptr", fam ? fam : this.fam, "Float", fam ? px : px * this.fs * this.us, "Int", style, "Int", 2, "Ptr*", &f)
        return f
    }

    static F(cx, px, bold := false) {
        k := px "|" (bold ? 1 : 0)
        if !cx.fc.Has(k)
            cx.fc[k] := this.Font(px * cx.s, bold ? 1 : 0)
        return cx.fc[k]
    }

    static Path(x, y, w, h, r) {
        pt := 0
        DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &pt)
        r := Max(0.5, Min(r, w / 2, h / 2))
        d := r * 2
        DllCall("gdiplus\GdipAddPathArc", "Ptr", pt, "Float", x, "Float", y, "Float", d, "Float", d, "Float", 180, "Float", 90)
        DllCall("gdiplus\GdipAddPathArc", "Ptr", pt, "Float", x + w - d, "Float", y, "Float", d, "Float", d, "Float", 270, "Float", 90)
        DllCall("gdiplus\GdipAddPathArc", "Ptr", pt, "Float", x + w - d, "Float", y + h - d, "Float", d, "Float", d, "Float", 0, "Float", 90)
        DllCall("gdiplus\GdipAddPathArc", "Ptr", pt, "Float", x, "Float", y + h - d, "Float", d, "Float", d, "Float", 90, "Float", 90)
        DllCall("gdiplus\GdipClosePathFigure", "Ptr", pt)
        return pt
    }

    static Brush(argb) {
        br := 0
        DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &br)
        return br
    }

    static Pen(argb, wid, dash := false) {
        pn := 0
        DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", wid, "Int", 2, "Ptr*", &pn)
        if dash {
            arr := Buffer(8, 0)
            NumPut("Float", 3, "Float", 3, arr)
            DllCall("gdiplus\GdipSetPenDashArray", "Ptr", pn, "Ptr", arr, "Int", 2)
        }
        return pn
    }

    static Rect(gr, x, y, w, h, argb) {
        br := this.Brush(argb)
        DllCall("gdiplus\GdipFillRectangle", "Ptr", gr, "Ptr", br, "Float", x, "Float", y, "Float", w, "Float", h)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", br)
    }

    static FillRR(gr, x, y, w, h, r, argb) {
        pt := this.Path(x, y, w, h, r)
        br := this.Brush(argb)
        DllCall("gdiplus\GdipFillPath", "Ptr", gr, "Ptr", br, "Ptr", pt)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", br)
        DllCall("gdiplus\GdipDeletePath", "Ptr", pt)
    }

    static StrokeRR(gr, x, y, w, h, r, argb, wid, dash := false) {
        pt := this.Path(x, y, w, h, r)
        pn := this.Pen(argb, wid, dash)
        DllCall("gdiplus\GdipDrawPath", "Ptr", gr, "Ptr", pn, "Ptr", pt)
        DllCall("gdiplus\GdipDeletePen", "Ptr", pn)
        DllCall("gdiplus\GdipDeletePath", "Ptr", pt)
    }

    static FillEllipse(gr, x, y, d, argb, brush := 0) {
        if brush
            DllCall("gdiplus\GdipSetSolidFillColor", "Ptr", brush, "UInt", argb)
        br := brush ? brush : this.Brush(argb)
        DllCall("gdiplus\GdipFillEllipse", "Ptr", gr, "Ptr", br, "Float", x, "Float", y, "Float", d, "Float", d)
        if !brush
            DllCall("gdiplus\GdipDeleteBrush", "Ptr", br)
    }

    static StrokeEllipse(gr, x, y, d, argb, wid) {
        pn := this.Pen(argb, wid)
        DllCall("gdiplus\GdipDrawEllipse", "Ptr", gr, "Ptr", pn, "Float", x, "Float", y, "Float", d, "Float", d)
        DllCall("gdiplus\GdipDeletePen", "Ptr", pn)
    }

    static Arc(gr, x, y, d, a0, sweep, argb, wid) {
        pn := this.Pen(argb, wid)
        DllCall("gdiplus\GdipSetPenStartCap", "Ptr", pn, "Int", 2)
        DllCall("gdiplus\GdipSetPenEndCap", "Ptr", pn, "Int", 2)
        DllCall("gdiplus\GdipDrawArc", "Ptr", gr, "Ptr", pn, "Float", x, "Float", y, "Float", d, "Float", d, "Float", a0, "Float", sweep)
        DllCall("gdiplus\GdipDeletePen", "Ptr", pn)
    }

    static Line(gr, x1, y1, x2, y2, argb, wid) {
        pn := this.Pen(argb, wid)
        DllCall("gdiplus\GdipSetPenStartCap", "Ptr", pn, "Int", 2)
        DllCall("gdiplus\GdipSetPenEndCap", "Ptr", pn, "Int", 2)
        DllCall("gdiplus\GdipDrawLine", "Ptr", gr, "Ptr", pn, "Float", x1, "Float", y1, "Float", x2, "Float", y2)
        DllCall("gdiplus\GdipDeletePen", "Ptr", pn)
    }

    static ClipRect(gr, x, y, w, h) {
        DllCall("gdiplus\GdipSetClipRect", "Ptr", gr, "Float", x, "Float", y, "Float", w, "Float", h, "Int", 0)
    }

    static ClipOff(gr) {
        DllCall("gdiplus\GdipResetClip", "Ptr", gr)
    }

    static TextSize(gr, font, str) {
        lay := this.RectF(0, 0, 2000, 200)
        bnd := Buffer(16, 0)
        DllCall("gdiplus\GdipMeasureString", "Ptr", gr, "WStr", str, "Int", -1, "Ptr", font, "Ptr", lay, "Ptr", this.sf, "Ptr", bnd, "Ptr", 0, "Ptr", 0)
        return [NumGet(bnd, 8, "Float"), NumGet(bnd, 12, "Float")]
    }

    static TextXY(gr, font, str, x, y, argb) {
        rc := this.RectF(Round(x), Round(y), 2000, 200)
        br := this.Brush(argb)
        DllCall("gdiplus\GdipDrawString", "Ptr", gr, "WStr", str, "Int", -1, "Ptr", font, "Ptr", rc, "Ptr", this.sf, "Ptr", br)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", br)
    }

    static TextIn(gr, font, str, rx, ry, rw, rh, argb) {
        sz := this.TextSize(gr, font, str)
        this.TextXY(gr, font, str, rx + (rw - sz[1]) / 2, ry + (rh - sz[2]) / 2, argb)
    }

    static TextAt(gr, font, str, x, rh, argb) {
        sz := this.TextSize(gr, font, str)
        this.TextXY(gr, font, str, x, (rh - sz[2]) / 2, argb)
    }

    static TextAtY(gr, font, str, x, ry, rh, argb) {
        sz := this.TextSize(gr, font, str)
        this.TextXY(gr, font, str, x, ry + (rh - sz[2]) / 2, argb)
    }

    static TextRY(gr, font, str, xr, ry, rh, argb) {
        sz := this.TextSize(gr, font, str)
        this.TextXY(gr, font, str, xr - sz[1], ry + (rh - sz[2]) / 2, argb)
    }

    static PrefW(gr, font, str) {
        if str = ""
            return 0
        return this.TextSize(gr, font, str "|")[1] - this.TextSize(gr, font, "|")[1]
    }

    static TextHl(gr, font, str, x, y, terms, argb, hcol := Th.c.accL) {
        n := StrLen(str)
        if n = 0
            return
        mark := []
        loop n
            mark.Push(0)
        any := false
        for t in terms {
            if t = ""
                continue
            p := InStr(str, t, "Locale", 1)
            while p {
                any := true
                loop StrLen(t) {
                    if p + A_Index - 1 <= n
                        mark[p + A_Index - 1] := 1
                }
                p := InStr(str, t, "Locale", p + StrLen(t))
            }
        }
        if !any {
            this.TextXY(gr, font, str, x, y, argb)
            return
        }
        i := 1
        while i <= n {
            j := i
            m := mark[i]
            while j < n && mark[j + 1] = m
                j++
            seg := SubStr(str, i, j - i + 1)
            this.TextXY(gr, font, seg, x + this.PrefW(gr, font, SubStr(str, 1, i - 1)), y, m ? hcol : argb)
            i := j + 1
        }
    }

    static Fit(gr, font, str, maxw) {
        str := SubStr(str, 1, 160)
        if this.TextSize(gr, font, str)[1] <= maxw
            return str
        lo := 0, hi := StrLen(str)
        while lo < hi {
            mid := (lo + hi + 1) // 2
            if this.TextSize(gr, font, SubStr(str, 1, mid) "…")[1] <= maxw
                lo := mid
            else
                hi := mid - 1
        }
        return SubStr(str, 1, lo) "…"
    }

    static Wrap(gr, font, text, maxw) {
        lines := []
        cur := ""
        for w in StrSplit(RegExReplace(text, "\s+", " "), " ") {
            if w = ""
                continue
            nxt := (cur = "") ? w : cur " " w
            if this.TextSize(gr, font, nxt)[1] <= maxw {
                cur := nxt
                continue
            }
            if cur != ""
                lines.Push(cur)
            cur := w
            while StrLen(cur) > 1 && this.TextSize(gr, font, cur)[1] > maxw {
                lo := 1
                hi := StrLen(cur) - 1
                while lo < hi {
                    mid := (lo + hi + 1) // 2
                    if this.TextSize(gr, font, SubStr(cur, 1, mid))[1] <= maxw
                        lo := mid
                    else
                        hi := mid - 1
                }
                lines.Push(SubStr(cur, 1, lo))
                cur := SubStr(cur, lo + 1)
            }
        }
        if cur != ""
            lines.Push(cur)
        return lines
    }

    static IPen(argb, wid) {
        pn := this.Pen(argb, wid)
        DllCall("gdiplus\GdipSetPenStartCap", "Ptr", pn, "Int", 2)
        DllCall("gdiplus\GdipSetPenEndCap", "Ptr", pn, "Int", 2)
        DllCall("gdiplus\GdipSetPenLineJoin", "Ptr", pn, "Int", 2)
        return pn
    }

    static Scl(pts, ox, oy, k) {
        out := []
        for i, v in pts
            out.Push(Mod(i, 2) ? ox + v * k : oy + v * k)
        return out
    }

    static PointBuffer(pts) {
        if pts is Buffer
            return pts
        b := Buffer(pts.Length * 4)
        for i, v in pts
            NumPut("Float", v, b, (i - 1) * 4)
        return b
    }

    static Poly(gr, pn, pts, closed := false) {
        b := this.PointBuffer(pts)
        DllCall(closed ? "gdiplus\GdipDrawPolygon" : "gdiplus\GdipDrawLines", "Ptr", gr, "Ptr", pn, "Ptr", b, "Int", b.Size // 8)
    }

    static FillPoly(gr, pts, argb) {
        b := this.PointBuffer(pts)
        br := this.Brush(argb)
        DllCall("gdiplus\GdipFillPolygon", "Ptr", gr, "Ptr", br, "Ptr", b, "Int", b.Size // 8, "Int", 0)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", br)
    }

    static CustomImg(id) {
        if this.cimg.Has(id)
            return this.cimg[id]
        img := 0
        try DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", CustomIconPath(id), "Ptr*", &img)
        this.cimg[id] := img
        return img
    }

    static CustomFree(id) {
        if !this.cimg.Has(id)
            return
        if this.cimg[id]
            DllCall("gdiplus\GdipDisposeImage", "Ptr", this.cimg[id])
        this.cimg.Delete(id)
    }

    static DrawCustom(gr, id, ox, oy, sz, col) {
        img := this.CustomImg(id)
        if !img
            return
        w := 0, h := 0
        DllCall("gdiplus\GdipGetImageWidth", "Ptr", img, "UInt*", &w)
        DllCall("gdiplus\GdipGetImageHeight", "Ptr", img, "UInt*", &h)
        tint := CustomIcons().Get(id, false)
        m := Buffer(100, 0)
        NumPut("Float", tint ? 0 : 1, m, 0)
        NumPut("Float", tint ? 0 : 1, m, 24)
        NumPut("Float", tint ? 0 : 1, m, 48)
        NumPut("Float", ((col >> 24) & 0xFF) / 255, m, 72)
        NumPut("Float", 1, m, 96)
        if tint {
            NumPut("Float", ((col >> 16) & 0xFF) / 255, m, 80)
            NumPut("Float", ((col >> 8) & 0xFF) / 255, m, 84)
            NumPut("Float", (col & 0xFF) / 255, m, 88)
        }
        ia := 0
        DllCall("gdiplus\GdipCreateImageAttributes", "Ptr*", &ia)
        if !ia
            return
        DllCall("gdiplus\GdipSetImageAttributesColorMatrix", "Ptr", ia, "Int", 0, "Int", 1, "Ptr", m, "Ptr", 0, "Int", 0)
        DllCall("gdiplus\GdipSetImageAttributesWrapMode", "Ptr", ia, "Int", 4, "UInt", 0, "Int", 0)
        DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", gr, "Int", 7)
        pad := sz * 0.04
        d := sz - 2 * pad
        DllCall("gdiplus\GdipDrawImageRectRect", "Ptr", gr, "Ptr", img, "Float", ox + pad, "Float", oy + pad, "Float", d, "Float", d
            , "Float", 0, "Float", 0, "Float", w, "Float", h, "Int", 2, "Ptr", ia, "Ptr", 0, "Ptr", 0)
        DllCall("gdiplus\GdipDisposeImageAttributes", "Ptr", ia)
    }

    static IconImport(path, askFn) {
        if !this.Init()
            return ""
        src := 0
        DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", path, "Ptr*", &src)
        if !src
            return ""
        w := 0, h := 0, fmt := 0
        DllCall("gdiplus\GdipGetImageWidth", "Ptr", src, "UInt*", &w)
        DllCall("gdiplus\GdipGetImageHeight", "Ptr", src, "UInt*", &h)
        DllCall("gdiplus\GdipGetImagePixelFormat", "Ptr", src, "UInt*", &fmt)
        dst := 0, gr := 0
        if w > 0 && h > 0
            DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", 64, "Int", 64, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &dst)
        if !dst {
            DllCall("gdiplus\GdipDisposeImage", "Ptr", src)
            return ""
        }
        DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", dst, "Ptr*", &gr)
        DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", gr, "Int", 7)
        DllCall("gdiplus\GdipSetPixelOffsetMode", "Ptr", gr, "Int", 2)
        DllCall("gdiplus\GdipGraphicsClear", "Ptr", gr, "UInt", 0)
        sc := Min(64 / w, 64 / h)
        dw := w * sc, dh := h * sc
        dx := (64 - dw) / 2, dy := (64 - dh) / 2
        DllCall("gdiplus\GdipDrawImageRectRect", "Ptr", gr, "Ptr", src, "Float", dx, "Float", dy, "Float", dw, "Float", dh
            , "Float", 0, "Float", 0, "Float", w, "Float", h, "Int", 2, "Ptr", 0, "Ptr", 0, "Ptr", 0)
        DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gr)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", src)

        hasAlpha := false
        if fmt & 0x40000 {
            total := 0, clear := 0
            loop 32 {
                py := Floor(dy) + (A_Index - 1) * Max(1, dh / 32)
                loop 32 {
                    px := Floor(dx) + (A_Index - 1) * Max(1, dw / 32)
                    if px >= 64 || py >= 64
                        continue
                    c := 0
                    DllCall("gdiplus\GdipBitmapGetPixel", "Ptr", dst, "Int", Floor(px), "Int", Floor(py), "UInt*", &c)
                    total++
                    if (c >> 24) < 40
                        clear++
                }
            }
            hasAlpha := total > 0 && clear / total >= 0.03
        }
        tint := hasAlpha ? (askFn(true) ? 1 : 0) : 0

        id := ""
        cust := CustomIcons()
        loop 99 {
            if !cust.Has("u" A_Index) {
                id := "u" A_Index
                break
            }
        }
        ok := false
        if id != "" {
            this.CustomFree(id)
            try {
                DirCreate(DATA_DIR "\icons")
                clsid := Buffer(16, 0)
                DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", clsid)
                ok := !DllCall("gdiplus\GdipSaveImageToFile", "Ptr", dst, "WStr", CustomIconPath(id), "Ptr", clsid, "Ptr", 0)
            }
        }
        DllCall("gdiplus\GdipDisposeImage", "Ptr", dst)
        if !ok
            return ""
        if !SaveOption(tint, "CustomIcons", id, "значок") {
            try FileDelete(CustomIconPath(id))
            return ""
        }
        CustomIcons(true)
        return id
    }

    static Icon(gr, name, ox, oy, sz, col, bg, wid := 1.8) {
        if SubStr(name, 1, 1) = "u" && CustomIcons().Has(name) {
            this.DrawCustom(gr, name, ox, oy, sz, col)
            return
        }
        k := sz / 24
        lw := wid * k
        pn := this.IPen(col, lw)
        Rc := (x, y, ww, hh, rad) => Gfx.StrokeRR(gr, ox + x * k, oy + y * k, ww * k, hh * k, rad * k, col, lw)
        Ls := (x1, y1, x2, y2) => DllCall("gdiplus\GdipDrawLine", "Ptr", gr, "Ptr", pn, "Float", ox + x1 * k, "Float", oy + y1 * k, "Float", ox + x2 * k, "Float", oy + y2 * k)
        El := (x, y, ww, hh) => DllCall("gdiplus\GdipDrawEllipse", "Ptr", gr, "Ptr", pn, "Float", ox + x * k, "Float", oy + y * k, "Float", ww * k, "Float", hh * k)
        Dt := (x, y, dd) => Gfx.FillEllipse(gr, ox + (x - dd / 2) * k, oy + (y - dd / 2) * k, dd * k, col)
        Pl := (pts, closed := false) => Gfx.Poly(gr, pn, Gfx.Scl(pts, ox, oy, k), closed)

        switch name {
        case "main":
            Pl([3, 11.5, 12, 4, 21, 11.5])
            Pl([5.5, 10, 5.5, 20, 18.5, 20, 18.5, 10])
            Pl([10, 20, 10, 14.5, 14, 14.5, 14, 20])
        case "star":
            Pl([12.0, 3.0, 14.47, 9.1, 21.04, 9.56, 15.99, 13.8, 17.58, 20.19, 12.0, 16.7, 6.42, 20.19, 8.01, 13.8, 2.96, 9.56, 9.53, 9.1], true)
        case "keys":
            Rc(2, 6, 20, 12, 3)
            Dt(6.5, 10, 1.7)
            Dt(10.5, 10, 1.7)
            Dt(14.5, 10, 1.7)
            Dt(18, 10, 1.7)
            Ls(7.5, 14.2, 16.5, 14.2)
        case "filters":
            Ls(4, 6, 20, 6)
            Ls(4, 12, 20, 12)
            Ls(4, 18, 20, 18)
        case "set":
            Ls(3, 6.5, 21, 6.5)
            Ls(3, 12, 21, 12)
            Ls(3, 17.5, 21, 17.5)
            for kn in [[8, 6.5], [16, 12], [10.5, 17.5]] {
                Gfx.FillEllipse(gr, ox + (kn[1] - 2.6) * k, oy + (kn[2] - 2.6) * k, 5.2 * k, bg)
                El(kn[1] - 2.6, kn[2] - 2.6, 5.2, 5.2)
            }
        case "ev":
            Ls(5.5, 3.5, 5.5, 21)
            Pl([5.5, 4.5, 19, 4.5, 15.5, 8.5, 19, 12.5, 5.5, 12.5])
        case "iss", "table":
            Rc(3, 5, 18, 14, 2.5)
            Ls(3, 10, 21, 10)
            Ls(9.5, 10, 9.5, 19)
        case "cheat":
            Rc(5, 3, 14, 18, 2.5)
            Ls(9, 8, 15, 8)
            Ls(9, 12, 15, 12)
            Ls(9, 16, 12.5, 16)
        case "book":
            Pl([12, 6, 9, 4.5, 3.5, 4.5, 3.5, 18, 9, 18, 12, 19.5, 15, 18, 20.5, 18, 20.5, 4.5, 15, 4.5, 12, 6])
            Ls(12, 6, 12, 19.5)
        case "ticket":
            Pl([4, 5, 20, 5, 20, 9, 18, 9, 18, 15, 20, 15, 20, 19, 4, 19, 4, 15, 6, 15, 6, 9, 4, 9], true)
            Ls(11, 6.5, 11, 8.5)
            Ls(11, 11, 11, 13)
            Ls(11, 15.5, 11, 17.5)
        case "car":
            Pl([4, 10, 6, 5, 18, 5, 20, 10, 20, 17, 4, 17, 4, 10], true)
            Ls(4, 10, 20, 10)
            Ls(7, 17, 7, 19)
            Ls(17, 17, 17, 19)
            Dt(7.5, 13.5, 2)
            Dt(16.5, 13.5, 2)
        case "briefcase":
            Rc(3, 8, 18, 12, 2)
            Pl([9, 8, 9, 4, 15, 4, 15, 8])
            Ls(3, 13, 21, 13)
            Ls(12, 12, 12, 15)
        case "skill":
            El(8, 3, 8, 8)
            Pl([5, 20, 5, 17, 8, 14, 16, 14, 19, 17, 19, 20])
            Pl([16.5, 7, 18, 8.5, 20, 9, 18, 9.5, 16.5, 11, 16, 9.5, 14, 9, 16, 8.5], true)
        case "clothes":
            Pl([8.5, 4, 3, 7.5, 5, 11.5, 7.5, 10.5, 7.5, 20, 16.5, 20, 16.5, 10.5, 19, 11.5, 21, 7.5, 15.5, 4], true)
            DllCall("gdiplus\GdipDrawArc", "Ptr", gr, "Ptr", pn, "Float", ox + 8.5 * k, "Float", oy + 1.5 * k
                , "Float", 7 * k, "Float", 5 * k, "Float", 0, "Float", 180)
        case "save":
            Rc(3.5, 3.5, 17, 17, 2.5)
            Pl([7.5, 3.5, 7.5, 8.5, 15.5, 8.5, 15.5, 3.5])
            Rc(7, 13.5, 10, 7, 1)
        case "snowflake":
            Pl([12, 2, 12, 22])
            Pl([3.34, 7, 20.66, 17])
            Pl([3.34, 17, 20.66, 7])
            Pl([9, 4, 12, 7, 15, 4])
            Pl([9, 20, 12, 17, 15, 20])
            Pl([3.6, 10.6, 7.67, 9.5, 6.57, 5.4])
            Pl([17.43, 18.6, 16.33, 14.5, 20.4, 13.4])
            Pl([3.6, 13.4, 7.67, 14.5, 6.57, 18.6])
            Pl([17.43, 5.4, 16.33, 9.5, 20.4, 10.6])
        case "check":
            Pl([5, 12.5, 10, 17.5, 19.5, 7])
        case "pin":
            DllCall("gdiplus\GdipDrawArc", "Ptr", gr, "Ptr", pn, "Float", ox + 5.5 * k, "Float", oy + 3 * k
                , "Float", 13 * k, "Float", 13 * k, "Float", 150, "Float", 240)
            Pl([6.37, 12.75, 12, 21, 17.63, 12.75])
            El(10, 7.5, 4, 4)
        case "term":
            Rc(3, 4.5, 18, 15, 3)
            Pl([7, 9.5, 10, 12, 7, 14.5])
            Ls(12.5, 14.5, 17, 14.5)
        case "msg":
            Rc(3, 4, 18, 13, 3.5)
            Pl([8.5, 17, 8.5, 20.5, 12.5, 17])
        case "shield":
            Pl([12, 3, 19.5, 6, 19.5, 12.5, 12, 21, 4.5, 12.5, 4.5, 6], true)
        case "headset":
            DllCall("gdiplus\GdipDrawArc", "Ptr", gr, "Ptr", pn, "Float", ox + 4 * k, "Float", oy + 4 * k
                , "Float", 16 * k, "Float", 16 * k, "Float", 180, "Float", 180)
            Rc(3, 12, 4.5, 7, 2)
            Rc(16.5, 12, 4.5, 7, 2)
        case "user":
            El(8, 3.5, 8, 8)
            DllCall("gdiplus\GdipDrawArc", "Ptr", gr, "Ptr", pn, "Float", ox + 4 * k, "Float", oy + 14 * k
                , "Float", 16 * k, "Float", 14 * k, "Float", 180, "Float", 180)
        case "male":
            El(3.5, 9.5, 11, 11)
            Ls(11.5, 12.5, 19.5, 4.5)
            Pl([14.5, 4.5, 19.5, 4.5, 19.5, 9.5])
        case "female":
            El(6.5, 3, 11, 11)
            Ls(12, 14, 12, 21)
            Ls(8.5, 18, 15.5, 18)
        case "search":
            El(3, 3, 13, 13)
            Ls(14.5, 14.5, 20.5, 20.5)
        case "bolt":
            Pl([13, 3, 5.5, 13.5, 11.5, 13.5, 10.5, 21, 18.5, 10, 12.5, 10], true)
        case "plus":
            Ls(12, 5, 12, 19)
            Ls(5, 12, 19, 12)
        case "minus":
            Ls(5, 12, 19, 12)
        case "play":
            Pl([7, 4.5, 19, 12, 7, 19.5], true)
        case "stop":
            Rc(6, 6, 12, 12, 2)
        case "list":
            Ls(8.5, 6.5, 20, 6.5)
            Ls(8.5, 12, 20, 12)
            Ls(8.5, 17.5, 20, 17.5)
            Dt(4.5, 6.5, 1.7)
            Dt(4.5, 12, 1.7)
            Dt(4.5, 17.5, 1.7)
        case "pencil":
            Pl([4, 20, 4.8, 15.6, 15.5, 4.9, 19.1, 8.5, 8.4, 19.2], true)
            Ls(13.2, 7.2, 16.8, 10.8)
        case "trash":
            Ls(4, 7, 20, 7)
            Pl([9, 7, 9, 4, 15, 4, 15, 7])
            Pl([6.5, 7, 7.5, 20, 16.5, 20, 17.5, 7])
        case "power":
            DllCall("gdiplus\GdipDrawArc", "Ptr", gr, "Ptr", pn, "Float", ox + 5 * k, "Float", oy + 5.5 * k
                , "Float", 14 * k, "Float", 14 * k, "Float", 310, "Float", 280)
            Ls(12, 3.5, 12, 12)
        case "reload":
            DllCall("gdiplus\GdipDrawArc", "Ptr", gr, "Ptr", pn, "Float", ox + 4.5 * k, "Float", oy + 5 * k
                , "Float", 15 * k, "Float", 15 * k, "Float", 0, "Float", 270)
            Pl([9, 2.5, 12.5, 5, 9, 7.5])
        case "eye":
            Pl([2, 12, 6, 7.5, 12, 5.5, 18, 7.5, 22, 12, 18, 16.5, 12, 18.5, 6, 16.5], true)
            El(9.5, 9.5, 5, 5)
        case "chev":
            Pl([9.5, 6, 15.5, 12, 9.5, 18])
        case "back":
            Ls(19, 12, 5, 12)
            Pl([10.5, 6.5, 5, 12, 10.5, 17.5])
        case "link":
            this.Arc(gr, ox + 11.5*k, oy + 2.5*k, 10*k, 225, 180, col, lw)
            this.Arc(gr, ox + 2.5*k, oy + 11.5*k, 10*k, 45, 180, col, lw)
            Ls(13, 4, 9.5, 7.5)
            Ls(20, 11, 16.5, 14.5)
            Ls(4, 13, 7.5, 9.5)
            Ls(11, 20, 14.5, 16.5)
            Ls(8, 16, 16, 8)
        case "download":
            Ls(12, 4, 12, 15)
            Pl([7, 10.5, 12, 15.5, 17, 10.5])
            Ls(5, 20, 19, 20)
        case "upload":
            Ls(12, 16, 12, 5)
            Pl([7, 9.5, 12, 4.5, 17, 9.5])
            Ls(5, 20, 19, 20)
        case "palette":
            El(3, 3, 18, 18)
            Dt(8, 9.5, 1.8)
            Dt(12.5, 7, 1.8)
            Dt(16.5, 10, 1.8)
            Dt(8.5, 14.5, 1.8)
        case "close":
            Ls(6.5, 6.5, 17.5, 17.5)
            Ls(17.5, 6.5, 6.5, 17.5)
            case "home2":
    Pl([3, 11.5, 12, 4, 21, 11.5])
    Rc(6, 11, 12, 9, 2)
    Ls(12, 20, 12, 15)

        }
        DllCall("gdiplus\GdipDeletePen", "Ptr", pn)
    }

    static Star(gr, x0, y0, r, argb, filled, wid := 1.5) {
        b := Buffer(80, 0)
        loop 10 {
            a := ((A_Index - 1) * 36 - 90) * 0.017453292519943295
            rad := Mod(A_Index, 2) ? r : r * 0.44
            NumPut("Float", x0 + rad * Cos(a), "Float", y0 + rad * Sin(a), b, (A_Index - 1) * 8)
        }
        if filled {
            br := this.Brush(argb)
            DllCall("gdiplus\GdipFillPolygon", "Ptr", gr, "Ptr", br, "Ptr", b, "Int", 10, "Int", 0)
            DllCall("gdiplus\GdipDeleteBrush", "Ptr", br)
        } else {
            pn := this.IPen(argb, wid)
            DllCall("gdiplus\GdipDrawPolygon", "Ptr", gr, "Ptr", pn, "Ptr", b, "Int", 10)
            DllCall("gdiplus\GdipDeletePen", "Ptr", pn)
        }
    }

    static Arrow(gr, cx0, cy0, dir, sz, argb, wid) {
        pn := this.IPen(argb, wid)
        h := sz / 2
        if dir = "up" {
            this.Poly(gr, pn, [cx0, cy0 + h, cx0, cy0 - h])
            this.Poly(gr, pn, [cx0 - h * 0.7, cy0 - h * 0.2, cx0, cy0 - h, cx0 + h * 0.7, cy0 - h * 0.2])
        } else if dir = "down" {
            this.Poly(gr, pn, [cx0, cy0 - h, cx0, cy0 + h])
            this.Poly(gr, pn, [cx0 - h * 0.7, cy0 + h * 0.2, cx0, cy0 + h, cx0 + h * 0.7, cy0 + h * 0.2])
        } else {
            this.Poly(gr, pn, [cx0 + h, cy0 - h * 0.8, cx0 + h, cy0 + h * 0.2, cx0 - h, cy0 + h * 0.2])
            this.Poly(gr, pn, [cx0 - h * 0.35, cy0 - h * 0.35, cx0 - h, cy0 + h * 0.2, cx0 - h * 0.35, cy0 + h * 0.75])
        }
        DllCall("gdiplus\GdipDeletePen", "Ptr", pn)
    }

    static Cap(cx, x, y, w, h, txt, font, hot := false, col := Th.c.txt, hcol := 0) {
        s := cx.s
        r := Min(6 * s, h / 3)
        this.FillRR(cx.gr, x, y + 3 * s, w, h, r, 0xFF111111)
        this.FillRR(cx.gr, x, y, w, h, r, hot ? Th.c.hoverFill : Th.c.line2)
        if IsObject(hcol) {
            sz := this.TextSize(cx.gr, font, txt)
            this.TextHl(cx.gr, font, txt, x + (w - sz[1]) / 2, y + (h - sz[2]) / 2, hcol, col)
        } else
            this.TextIn(cx.gr, font, txt, x, y, w, h, col)
    }

    static KeyBitmap(w, h, txt, cap, hot, bg := Th.c.card, right := true, hint := "") => this.Render(w, h, (cx) => Gfx.DrawKey(cx, txt, cap, hot, right, hint), bg)

    static DrawKey(cx, txt, cap, hot, right, hint := "") {
        s := cx.s
        gr := cx.gr
        ch := (cx.h >= 32 * s) ? 25 * s : 22 * s
        y := (cx.h - ch - 3 * s) / 2
        fnt := this.F(cx, 12, true)
        if cap {
            lab := "нажмите клавишу…"
            pw := Min(cx.w, this.TextSize(gr, cx.fm, lab)[1] + 28 * s)
            px := right ? cx.w - pw : (cx.w - pw) / 2
            this.FillRR(gr, px, y, pw, ch + 3 * s, 7 * s, Th.c.selC)
            this.StrokeRR(gr, px + 0.5, y + 0.5, pw - 1, ch + 3 * s - 1, 7 * s, Th.c.acc, 1)
            this.TextIn(gr, cx.fm, lab, px, y, pw, ch + 3 * s, Th.c.accL)
            return
        }
        parts := []
        if txt = ""
            parts.Push("-")
        else {
            for t in StrSplit(txt, "+") {
                if t != ""
                    parts.Push(StrLen(t) = 1 ? StrUpper(t) : t)
            }
        }
        ws := []
        gap := 14 * s
        tot := gap * (parts.Length - 1)
        for t in parts {
            cw := Max((parts.Length = 1 && cx.w >= 156*s ? 68 : 28) * s, this.TextSize(gr, fnt, t)[1] + 20 * s)
            ws.Push(cw)
            tot += cw
        }
        x := right ? cx.w - tot - 1 : (cx.w - tot) / 2
        if hint != "" {
            font := this.F(cx, 12)
            if txt != ""
                hint := "Клавиша"
            this.TextAtY(gr, font, hint, 0, 0, cx.h, (hot && txt = "") ? Th.c.accL : Th.c.dimL)
            if txt != "" && x < this.TextSize(gr, font, hint)[1] + 10 * s {
                width := cx.w - this.TextSize(gr, font, hint)[1] - 12 * s
                this.Cap(cx, cx.w - width - 1, y, width, ch, this.Fit(gr, fnt, txt, width - 12 * s), fnt, hot, Th.c.txt)
                return
            }
        }
        for i, t in parts {
            this.Cap(cx, x, y, ws[i], ch, t, fnt, hot, (txt = "") ? Th.c.dim : Th.c.txt)
            x += ws[i]
            if i < parts.Length {
                this.TextIn(gr, this.F(cx, 11), "+", x, y, gap, ch, Th.c.dim2)
                x += gap
            }
        }
    }

    static TogBitmap(w, h, text, on, hot, style := "", bg := Th.c.card) => this.Render(w, h, (cx) => Gfx.DrawTog(cx, text, on, hot, style), bg)

    static DrawTog(cx, text, on, hot, style) {
        s := cx.s
        h := cx.h
        gr := cx.gr
        if style = "switch" {
            x := cx.w - 36 * s
            y := (h - 20 * s) / 2
            track := on ? (hot ? Th.c.accH : Th.c.acc) : (hot ? Th.c.dim2 : Th.c.line2)
            this.FillRR(gr, x, y, 36 * s, 20 * s, 10 * s, track)
            this.FillEllipse(gr, x + (on ? 19 : 3) * s, y + 3 * s, 14 * s, on ? Th.c.onacc : Th.c.hi)
            this.TextAt(gr, this.F(cx, 13), text, 0, h, hot || on ? Th.c.hi : Th.c.txt2)
            return
        }
        if style = "check" {
            d := 20 * s
            by := (h - d) / 2
            if on {
                this.FillRR(gr, 0, by, d, d, 5 * s, hot ? Th.c.accH : Th.c.acc)
                this.Line(gr, 5 * s, by + 10 * s, 8.5 * s, by + 13.5 * s, Th.c.onacc, 2 * s)
                this.Line(gr, 8.5 * s, by + 13.5 * s, 15 * s, by + 6.5 * s, Th.c.onacc, 2 * s)
            } else
                this.StrokeRR(gr, 0.75, by + 0.75, d - 1.5, d - 1.5, 5 * s, hot ? Th.c.acc : Th.c.line2, 1.5)
            this.TextAt(gr, this.F(cx, 13), text, d + 10 * s, h, Th.c.txt2)
            return
        }
        if style = "radio" {
            this.FillRR(gr, 0, 0, cx.w, h, 10 * s, on ? (hot ? Th.c.hoverSelected : Th.c.sel) : (hot ? Th.c.hoverFill : Th.c.card))
            this.StrokeRR(gr, 0.5, 0.5, cx.w - 1, h - 1, 10 * s, on ? Th.c.acc : Th.c.line, 1)
            d := 18 * s
            bx := 16 * s
            by := (h - d) / 2
            if on {
                this.StrokeEllipse(gr, bx + 0.75 * s, by + 0.75 * s, d - 1.5 * s, Th.c.accL, 1.5 * s)
                this.FillEllipse(gr, bx + 5 * s, by + 5 * s, d - 10 * s, Th.c.accL)
            } else
                this.StrokeEllipse(gr, bx + 0.75 * s, by + 0.75 * s, d - 1.5 * s, Th.c.dim2, 1.5 * s)
            this.TextAt(gr, this.F(cx, 14), text, 46 * s, h, on ? Th.c.hi : Th.c.txt2)
            return
        }
        if style = "male" || style = "female" {
            this.FillRR(gr, 0, 0, cx.w, h, 12 * s, on ? (hot ? Th.c.hoverSelected : Th.c.selB) : (hot ? Th.c.hoverFill : Th.c.field))
            this.StrokeRR(gr, 0.5, 0.5, cx.w - 1, h - 1, 12 * s, on ? Th.c.accD : Th.c.line2, 1)
            isz := 22 * s
            this.Icon(gr, style, 16 * s, (h - isz) / 2, isz, on ? Th.c.txt : Th.c.dim2, 0xFF000000, 1.9)
            this.TextAt(gr, this.F(cx, 15, true), text, 48 * s, h, on ? Th.c.txt : Th.c.dim2)
            return
        }
        this.FillRR(gr, 0, 0, cx.w, h, 10 * s, on ? (hot ? Th.c.hoverSelected : Th.c.selB) : (hot ? Th.c.hoverFill : Th.c.field))
        this.StrokeRR(gr, 0.5, 0.5, cx.w - 1, h - 1, 10 * s, hot ? Th.c.acc : on ? ((Th.c.acc & 0xFFFFFF) | 0xA6000000) : Th.c.line, 1)
        d := 16 * s
        bx := 11 * s
        by := (h - d) / 2
        if on {
            this.FillEllipse(gr, bx, by, d, Th.c.acc)
            this.Line(gr, bx + 4.6 * s, by + 8.4 * s, bx + 7 * s, by + 10.8 * s, 0xFFFFFFFF, 1.8 * s)
            this.Line(gr, bx + 7 * s, by + 10.8 * s, bx + 11.6 * s, by + 5.6 * s, 0xFFFFFFFF, 1.8 * s)
        } else
            this.StrokeEllipse(gr, bx + 0.75 * s, by + 0.75 * s, d - 1.5 * s, Th.c.dim2, 1.5 * s)
        ft := this.F(cx, 12)
        lab := this.Fit(gr, ft, text, cx.w - 34 * s - 6 * s)
        this.TextAt(gr, ft, lab, 34 * s, h, on ? Th.c.txt : Th.c.dim2)
    }

    static SegBitmap(w, h, labels, sel, bg := Th.c.card, hot := 0, pos := 0) => this.Render(w, h, (cx) => Gfx.DrawSeg(cx, labels, sel, hot, pos ? pos : sel), bg)

    static DrawSeg(cx, labels, sel, hot, pos) {
        s := cx.s
        gr := cx.gr
        this.CardBase(cx, 9, Th.c.field, Th.c.line2)
        n := labels.Length
        sw := (cx.w - 4 * s) / n
        this.FillRR(gr, 3*s + (pos-1)*sw, 2*s, sw-2*s, cx.h-4*s, 7*s, hot = sel ? Th.c.hoverSelected : Th.c.hov2)
        for i, t in labels {
            sx := 2 * s + (i - 1) * sw
            if i = hot && i != sel && pos = sel {
                fill := Th.c.hoverFill
                this.FillRR(gr, sx + s, 2 * s, sw - 2 * s, cx.h - 4 * s, 7 * s, fill)
            }
            this.TextIn(gr, cx.fs, this.Fit(gr, cx.fs, t, sw - 4*s), sx, 0, sw, cx.h, (i = sel) ? Th.c.hi : Th.c.dim)
        }
    }

    static BtnBitmap(w, h, text, icon, kind, hot, bg, press := 0) => this.Render(w, h, (cx) => Gfx.DrawBtn(cx, text, icon, kind, hot, press), bg)

    static DrawBtn(cx, text, icon, kind, hot, press := 0) {
        s := cx.s
        gr := cx.gr
        w := cx.w
        h := cx.h
        if press {
            DllCall("gdiplus\GdipTranslateWorldTransform", "Ptr", gr, "Float", s, "Float", s, "Int", 0)
            DllCall("gdiplus\GdipScaleWorldTransform", "Ptr", gr, "Float", 1-2*s/w, "Float", 1-2*s/h, "Int", 0)
        }
        if kind = "guide" {
            d := Min(w, h) - 2 * s
            this.FillEllipse(gr, (w-d)/2, (h-d)/2, d, hot ? Th.c.acc : Th.c.line2)
            this.FillEllipse(gr, (w-d)/2+s, (h-d)/2+s, d-2*s, hot ? Th.c.hoverFill : Th.c.card)
            font := this.F(cx, 15, true)
            this.TextAt(gr, font, text, (w-this.TextSize(gr, font, text)[1])/2, h, hot ? Th.c.acc : Th.c.hi)
            return
        }
        if kind = "min" || kind = "close" || kind = "back" {
            if hot
                this.Rect(gr, 0, 0, w, h, (kind = "close") ? 0xFFE5484D : Th.c.hoverFill)
            col := hot ? Th.c.hi : Th.c.dim
            mx := w / 2, my := h / 2
            if kind = "back"
                this.Icon(gr, "back", mx - 9 * s, my - 9 * s, 18 * s, col, Th.c.bar, 1.7)
            else if kind = "min"
                this.Line(gr, mx - 6 * s, my, mx + 6 * s, my, col, 1.4 * s)
            else {
                this.Line(gr, mx - 6 * s, my - 6 * s, mx + 6 * s, my + 6 * s, col, 1.4 * s)
                this.Line(gr, mx + 6 * s, my - 6 * s, mx - 6 * s, my + 6 * s, col, 1.4 * s)
            }
            return
        }
        if kind = "sel" {
            this.FillRR(gr, 0, 0, w, h, 8 * s, hot ? Th.c.hoverFill : Th.c.field)
            this.StrokeRR(gr, 0.5, 0.5, w - 1, h - 1, 8 * s, hot ? Th.c.acc : Th.c.line2, 1)
            fsel := this.F(cx, 13)
            left := 14 * s
            if icon = "snowflake" {
                this.Icon(gr, icon, left, (h - 18*s)/2, 18*s, Th.c.hi, hot ? Th.c.hoverFill : Th.c.field)
                left += 26 * s
            }
            this.TextAt(gr, fsel, this.Fit(gr, fsel, text, w - left - 36 * s), left, h, (icon = "ph") ? Th.c.dim2 : Th.c.hi)
            this.FillPoly(gr, [w - 27 * s, h / 2 - 3 * s, w - 15 * s, h / 2 - 3 * s, w - 21 * s, h / 2 + 4 * s], Th.c.hi)
            return
        }
        if kind = "ghost" {
            if hot
                this.FillRR(gr, 0, 0, w, h, 8 * s, Th.c.hoverFill)
            isz := 18 * s
            this.Icon(gr, icon, (w - isz) / 2, (h - isz) / 2, isz, hot ? Th.c.hi : Th.c.dim, hot ? Th.c.hoverFill : Th.c.card, 1.8)
            return
        }
        r := Min(8 * s, h / 2.6)
        tcol := Th.c.txt
        bold := true
        px := 13
        stroke := 0
        switch kind {
        case "p":
            face := hot ? Th.c.accH : Th.c.acc
            tcol := Th.c.onacc
        case "ab":
            face := hot ? Th.c.accH : Th.c.acc
            tcol := Th.c.onacc
            px := 18
        case "nb":
            face := hot ? Th.c.hoverFill : Th.c.line2
            stroke := Th.c.hov2
            px := 18
        case "io", "ioLarge":
            if kind = "ioLarge"
                px := 16
            face := hot ? Th.c.hoverFill : Th.c.field
            stroke := hot ? Th.c.line2 : Th.c.line
            tcol := hot ? Th.c.hi : Th.c.txt
        case "o":
            face := hot ? Th.c.hoverFill : 0
            stroke := Th.c.hov2
            bold := false
        case "d":
            face := hot ? 0xFFE5484D : 0xFF5A2326
            tcol := 0xFFFFFFFF
        case "ok":
            face := hot ? 0xFF55CB67 : 0xFF3FB950
            tcol := Th.c.onacc
        default:
            face := hot ? Th.c.hoverFill : Th.c.line2
            tcol := Th.c.hi
        }
        if hot && kind != "d" && kind != "ok"
            stroke := (kind = "p" || kind = "ab") ? Th.c.accL : Th.c.acc
        if face
            this.FillRR(gr, 0, 0, w, h, r, face)
        if stroke
            this.StrokeRR(gr, 0.5, 0.5, w - 1, h - 1, r, stroke, 1)
        if icon = "filters" {
            this.Icon(gr, icon, (w - 18*s)/2, (h - 18*s)/2, 18*s, tcol, face, 2)
            return
        }
        isz := (icon = "") ? 0 : 13 * s
        gap := (icon = "" || text = "") ? 0 : 8 * s
        room := w - 16 * s
        fnt := this.F(cx, px, bold)
        tw := this.TextSize(gr, fnt, text)[1]
        while isz + gap + tw > room && px > 10 {
            px -= 1
            fnt := this.F(cx, px, bold)
            tw := this.TextSize(gr, fnt, text)[1]
        }
        if isz + gap + tw > room && text != "" {
            text := this.Fit(gr, fnt, text, room - isz - gap)
            tw := this.TextSize(gr, fnt, text)[1]
        }
        x := (w - (isz + gap + tw)) / 2
        if icon = "star"
            this.Star(gr, x + isz / 2, h / 2, 6.8 * s, Th.c.txt, false, 1.4 * s)
        else if icon = "starf"
            this.Star(gr, x + isz / 2, h / 2, 6.8 * s, 0xFFFACC15, true)
        else if icon != ""
            this.Icon(gr, icon, x, (h - isz) / 2, isz, tcol, face ? face : Th.c.card, 1.9)
        this.TextAt(gr, fnt, text, x + isz + gap, h, tcol)
    }

    static InputBitmap(w, h, focus, bg := Th.c.bg) => this.Render(w, h, (cx) => Gfx.DrawInput(cx, focus), bg)

    static DrawInput(cx, focus) {
        s := cx.s
        this.FillRR(cx.gr, 0, 0, cx.w, cx.h, 8 * s, Th.c.field)
        if focus
            this.StrokeRR(cx.gr, 0.75, 0.75, cx.w - 1.5, cx.h - 1.5, 8 * s, Th.c.acc, 1.5)
        else
            this.StrokeRR(cx.gr, 0.5, 0.5, cx.w - 1, cx.h - 1, 8 * s, Th.c.line2, 1)
    }

    static CardBase(cx, r := 14, fill := Th.c.card, border := Th.c.line) {
        r *= cx.s
        this.FillRR(cx.gr, 0, 0, cx.w, cx.h, r, fill)
        this.StrokeRR(cx.gr, 0.5, 0.5, cx.w - 1, cx.h - 1, r, border, 1)
    }

    static CardBitmap(w, h, title, right, bg := Th.c.bg) => this.Render(w, h, (cx) => Gfx.DrawCard(cx, title, right), bg)

    static DialogBadgeBitmap(w, h, icon) => this.Render(w, h, (cx) => Gfx.DrawDialogBadge(cx, icon), Th.c.card)

    static DrawDialogBadge(cx, icon) {
        s := cx.s
        this.CardBase(cx, 12, Th.c.field, Th.c.line2)
        this.Icon(cx.gr, icon, (cx.w - 22 * s) / 2, (cx.h - 22 * s) / 2, 22 * s, Th.c.hi, Th.c.field, 2)
    }

    static DialogTagBitmap(w, h, label) => this.Render(w, h, (cx) => Gfx.DrawDialogTag(cx, label), Th.c.card)

    static DrawDialogTag(cx, label) {
        s := cx.s
        this.CardBase(cx, 8, Th.c.field)
        this.TextIn(cx.gr, this.F(cx, 10, true), label, 0, 0, cx.w, cx.h, Th.c.txt)
    }

    static DrawCard(cx, title, right) {
        s := cx.s
        this.CardBase(cx)
        if title != ""
            this.TextAtY(cx.gr, this.F(cx, 15, true), title, 16 * s, 6 * s, 22 * s, Th.c.hi)
        if right != ""
            this.TextRY(cx.gr, cx.fs, right, cx.w - 16 * s, 6 * s, 22 * s, Th.c.dim)
    }

    static HeadBitmap(w, h) => this.Render(w, h, (cx) => Gfx.DrawHead(cx), Th.c.bar)

    static DrawHead(cx) {
        global APP_VERSION
        s := cx.s
        gr := cx.gr
        pts := this.PointBuffer(this.Scl([25, 13, 16, 25, 23, 25, 22, 33, 31, 21, 24, 21], 0, 0, s))
        this.FillPoly(gr, pts, Th.c.acc)
        font := this.F(cx, 16, true)
        this.TextAt(gr, font, "MJBinder", 44 * s, cx.h, Th.c.hi)
        vx := 56 * s + this.TextSize(gr, font, "MJBinder")[1]
        this.TextAt(gr, this.F(cx, 12), "v" APP_VERSION, vx, cx.h, Th.c.dim)
        this.Rect(gr, 0, cx.h - 1 * s, cx.w, 1 * s, Th.c.line0)
    }

    static SideBitmap(w, h, icon, label, active, hot, dy) => this.Render(w, h, (cx) => Gfx.DrawSide(cx, icon, label, active, hot, dy), Th.c.side)

    static DrawSide(cx, icon, label, active, hot, dy) {
        s := cx.s
        h := cx.h
        gr := cx.gr
        bg := Th.c.side
        if hot && !active {
            bg := Th.c.hoverFill
            this.FillRR(gr, 0, 0, cx.w, h, 9 * s, bg)
        }
        if Abs(dy * s) < h {
            bg := active && hot && dy = 0 ? Th.c.hoverSelected : Th.c.sel
            this.FillRR(gr, 0, dy * s, cx.w, h, 9 * s, bg)
        }
        isz := 22 * s
        col := active ? Th.c.hi : hot ? Th.c.txt2 : Th.c.dim
        this.Icon(gr, icon, 9 * s, (h - isz) / 2, isz, active ? Th.c.accL : col, bg, 1.7)
        size := 16
        while size > 12 && this.TextSize(gr, this.F(cx, size), label)[1] > cx.w - 48*s
            size--
        this.TextAt(gr, this.F(cx, size), label, 41 * s, h, col)
    }

    static PopHeadBitmap(w, h, title, icon, sub) => this.Render(w, h, (cx) => Gfx.DrawPopHead(cx, title, icon, sub), Th.c.bar)

    static DrawPopHead(cx, title, icon, sub) {
        s := cx.s
        gr := cx.gr
        x := (sub ? 46 : 16) * s
        isz := 22 * s
        this.Icon(gr, icon, x, (cx.h - isz) / 2, isz, Th.c.accL, Th.c.bar, 1.7)
        this.TextAt(gr, this.F(cx, 15, true), title, x + isz + 10 * s, cx.h, Th.c.hi)
        this.Rect(gr, 0, cx.h - 1 * s, cx.w, 1 * s, Th.c.line0)
    }

    static PopRowBitmap(w, h, icon, label, hint, go, on, sel) => this.Render(w, h, (cx) => Gfx.DrawPopRow(cx, icon, label, hint, go, on, sel), Th.c.side)

    static DrawPopRow(cx, icon, label, hint, go, on, sel) {
        s := cx.s
        gr := cx.gr
        h := cx.h
        bg := Th.c.side
        if sel {
            bg := Th.c.sel
            this.FillRR(gr, 0, 0, cx.w, h, 9 * s, bg)
        }
        isz := 21 * s
        col := sel ? Th.c.hi : Th.c.dim
        this.Icon(gr, icon, 12 * s, (h - isz) / 2, isz, col, bg, 1.7)
        fnt := this.F(cx, 15)
        label := this.Fit(gr, fnt, label, cx.w - (on ? 76 : 56) * s)
        this.TextAt(gr, fnt, label, 44 * s, h, col)
        if on {
            lw := this.TextSize(gr, fnt, label)[1]
            this.FillEllipse(gr, 44 * s + lw + 10 * s, (h - 8 * s) / 2, 8 * s, 0xFF3FB950)
        }
        rx := cx.w - 12 * s
        if go
            this.Icon(gr, "chev", rx - 16 * s, (h - 16 * s) / 2, 16 * s, Th.c.dim, bg, 1.8)
        else if hint != "" {
            fb := this.F(cx, 12, true)
            kw := Max(34 * s, this.TextSize(gr, fb, hint)[1] + 18 * s)
            kh := 22 * s
            this.Cap(cx, rx - kw, (h - kh) / 2 - 1 * s, kw, kh, hint, fb)
        }
    }

    static PopFootBitmap(w, h, text) => this.Render(w, h, (cx) => Gfx.DrawPopFoot(cx, text), Th.c.bar)

    static DrawPopFoot(cx, text) {
        s := cx.s
        this.Rect(cx.gr, 0, 0, cx.w, 1 * s, Th.c.line0)
        this.TextAt(cx.gr, this.F(cx, 12), text, 16 * s, cx.h, Th.c.dim)
    }

    static SideCardBitmap(w, h, day, goal, key, pct) => this.Render(w, h, (cx) => Gfx.DrawSideCard(cx, day, goal, key, pct), Th.c.side)

    static DrawSideCard(cx, day, goal, key, pct) {
        s := cx.s
        gr := cx.gr
        reveal := Settings.sideReveal
        fade := Max(0, (reveal - 0.3) / 0.7)
        opacity := fade*fade*(3 - 2*fade)
        label := this.F(cx, 13)
        if opacity {
            this.TextAtY(gr, label, "Сегодня", 10*s, 20*s, 24*s, Th.c.dim)
            count := goal ? day " / " goal : String(day)
            this.TextRY(gr, this.F(cx, 14, true), count, cx.w - 10*s, 20*s, 24*s, Th.c.hi)
        }
        keyY := 60*s
        if opacity && goal {
            w := cx.w - 20*s
            this.FillRR(gr, 10*s, 46*s, w, 4*s, 2*s, Th.c.line2)
            if w * pct >= 1
                this.FillRR(gr, 10*s, 46*s, w*pct, 4*s, 2*s, pct >= 1 ? 0xFF3FB950 : Th.c.acc)
        }
        if opacity > 0 && opacity < 1
            this.Rect(gr, 0, 0, cx.w, 54*s, (Round(255*(1-opacity)) << 24) | (Th.c.side & 0xFFFFFF))
        slide := Min(1, reveal / 0.4)
        lineY := 48 - 36*slide*slide*(3 - 2*slide)
        this.Rect(gr, 10*s, lineY*s, cx.w - 20*s, 1, Th.c.line)
        this.TextAtY(gr, label, "Меню", 10*s, keyY + 2*s, 24*s, Th.c.dim)
        fb := this.F(cx, 13, true)
        kt := this.Fit(gr, fb, key = "" ? "–" : key, 88*s)
        kw := Max(68*s, this.TextSize(gr, fb, kt)[1] + 16*s)
        this.Cap(cx, cx.w - kw - 10*s, keyY, kw, 25*s, kt, fb)
    }

    static MainRepBitmap(w, h, day, goal, week, weekGoal, days, today, sel, st) => this.Render(w, h, (cx) => Gfx.DrawMainRep(cx, day, goal, week, weekGoal, days, today, sel, st))

    static DrawMainRep(cx, day, goal, week, weekGoal, days, today, sel, st) {
        s := cx.s
        gr := cx.gr
        this.CardBase(cx)
        d := 140 * s
        rx := 24 * s, ry := (cx.h - d) / 2
        wid := 10 * s
        this.StrokeEllipse(gr, rx + wid / 2, ry + wid / 2, d - wid, Th.c.line2, wid)
        pct := st.fill[1]
        if pct > 0
            this.Arc(gr, rx + wid / 2, ry + wid / 2, d - wid, -90, (pct >= 1) ? 359.9 : 360 * pct, (pct >= 1) ? 0xFF3FB950 : Th.c.acc, wid)
        big := this.F(cx, 40, true)
        this.TextIn(gr, big, String(day), rx, ry + 30 * s, d, 50 * s, Th.c.txt)
        this.TextIn(gr, this.F(cx, 13), goal ? "из " goal : "репортов", rx, ry + 82 * s, d, 22 * s, Th.c.dim)
        tx := 180 * s
        titleFont := this.F(cx, 18, true)
        if this.TextSize(gr, titleFont, "Репорты сегодня")[1] > 168*s
            titleFont := this.F(cx, 16, true)
        this.TextAtY(gr, titleFont, "Репорты сегодня", tx, 40*s, 24*s, Th.c.hi)
        left := Max(0, goal - day)
        status := !goal ? "Без нормы" : left ? "До нормы ещё " left : "Норма выполнена"
        statusFont := this.F(cx, 16)
        if left && this.TextSize(gr, statusFont, status)[1] > 168*s
            status := "Осталось " left
        if this.TextSize(gr, statusFont, status)[1] > 168*s
            statusFont := this.F(cx, 14)
        this.TextAtY(gr, statusFont, status, tx, 68*s, 22*s, goal && !left ? 0xFF3FB950 : Th.c.dimL)
        this.Rect(gr, 356*s, 24*s, 1, cx.h - 48*s, Th.c.line)
        sx := 372*s
        this.TextAtY(gr, this.F(cx, 14), "За неделю", sx, 20*s, 24*s, Th.c.dim)
        progress := weekGoal ? week " / " weekGoal : String(week)
        progressFont := this.F(cx, 17, true)
        if this.TextSize(gr, progressFont, progress)[1] > 136*s
            progressFont := this.F(cx, 14, true)
        this.TextRY(gr, progressFont, progress, cx.w - 24*s, 20*s, 24*s, Th.c.hi)
        base := cx.h - 52*s
        names := ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
        bw := 21 * s
        pitch := (cx.w - 24 * s - sx - bw) / 6
        st.rects := []
        loop 7 {
            bh := (4 + 60 * st.fill[A_Index+1]) * s
            bx := sx + (A_Index - 1) * pitch
            isT := (A_Index = today)
            isS := (A_Index = sel)
            col := isT ? Th.c.acc : isS ? Th.c.dim2 : days[A_Index] ? Th.c.hov2 : Th.c.line2
            this.FillRR(gr, bx, base - bh, bw, bh, 6 * s, col)
            if isS
                this.StrokeRR(gr, bx + 0.5, base - bh + 0.5, bw - 1, bh - 1, 6 * s, Th.c.accL, 1.2 * s)
            this.TextIn(gr, this.F(cx, 12, isT || isS), names[A_Index], bx - 6 * s, base + 8 * s, bw + 12 * s, 18 * s, isT ? Th.c.accL : isS ? Th.c.txt : Th.c.dim2)
            st.rects.Push([bx, bw])
        }
        if sel >= 1 && sel <= 7 {
            fb := this.F(cx, 12, true)
            lab := names[sel] ": " days[sel]
            pw := this.TextSize(gr, fb, lab)[1] + 18 * s
            ph := 24 * s
            r := st.rects[sel]
            bh := (4 + 60 * st.fill[sel+1]) * s
            px := Min(Max(r[1] + r[2] / 2 - pw / 2, sx - 8 * s), cx.w - 12 * s - pw)
            py := base - bh - ph - 8 * s
            this.FillRR(gr, px, py, pw, ph, 8 * s, Th.c.sel)
            this.StrokeRR(gr, px + 0.5, py + 0.5, pw - 1, ph - 1, 8 * s, Th.c.acc, 1)
            this.TextIn(gr, fb, lab, px, py, pw, ph, Th.c.hi)
        }
    }

    static MainKeysBitmap(w, h) => this.Render(w, h, (cx) => Gfx.DrawMainKeys(cx))

    static DrawMainKeys(cx) {
        s := cx.s
        this.CardBase(cx)
        for i, label in ["Быстрое меню", "Команды при входе", "Убрать репорт", "Добавить репорт"] {
            y := (i - 1) * Settings.KEY_ROW * s
            this.TextAtY(cx.gr, this.F(cx, 15), label, 20*s, y, Settings.KEY_ROW*s, Th.c.txt2)
            if i > 1
                this.Rect(cx.gr, 20*s, y, cx.w - 40*s, 1, Th.c.line)
        }
    }

    static SearchBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawSearch(cx, st))

    static DrawSearch(cx, st) {
        s := cx.s
        gr := cx.gr
        this.FillRR(gr, 0, 0, cx.w, cx.h, 12 * s, Th.c.field)
        if st.focus
            this.StrokeRR(gr, 1, 1, cx.w - 2, cx.h - 2, 12 * s, Th.c.acc, 2)
        else
            this.StrokeRR(gr, 0.5, 0.5, cx.w - 1, cx.h - 1, 12 * s, Th.c.line2, 1)
        isz := 17 * s
        this.Icon(gr, "search", 14 * s, (cx.h - isz) / 2, isz, Th.c.accL, Th.c.field, 2)
        st.reserve := 70 * s
        if st.text = "" {
            this.TextRY(gr, cx.fs, String(st.count), cx.w - 18 * s, 0, cx.h, Th.c.dim2)
            return
        }
        xs := 24 * s
        this.Icon(gr, "close", cx.w - xs - 8 * s, (cx.h - xs) / 2, xs, Th.c.dim, Th.c.field, 1.8)
        st.reserve := 44 * s
        if st.alt != "" {
            lab := "раскладка: " st.alt
            fnt := this.F(cx, 12)
            pw := this.TextSize(gr, fnt, lab)[1] + 28 * s
            px := cx.w - 44 * s - pw
            this.FillRR(gr, px, (cx.h - 28 * s) / 2, pw, 28 * s, 9 * s, Th.c.sel)
            this.TextIn(gr, fnt, lab, px, (cx.h - 28 * s) / 2, pw, 28 * s, Th.c.accL)
            st.reserve := cx.w - px + 8 * s
        }
    }

    static SearchHintBitmap(w, h) => this.Render(w, h, (cx) => Gfx.DrawSearchHint(cx))

    static DrawSearchHint(cx) {
        s := cx.s
        fb := this.F(cx, 11, true)
        cw1 := this.TextSize(cx.gr, fb, "Ctrl")[1] + 14 * s
        cw2 := 22 * s
        x2 := cx.w - cw2 - 1
        x1 := x2 - 4 * s - cw1
        y := (cx.h - 19 * s) / 2
        this.Cap(cx, x2, y, cw2, 16 * s, "F", fb)
        this.Cap(cx, x1, y, cw1, 16 * s, "Ctrl", fb)
        this.TextRY(cx.gr, this.F(cx, 12), "Поиск", x1 - 8 * s, y, 16 * s, Th.c.dim)
    }

    static ChipsBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawChips(cx, st))

    static DrawChips(cx, st) {
        s := cx.s
        gr := cx.gr
        st.rects := []
        x := 0
        fnt := this.F(cx, 13)
        for i, c in st.chips {
            n := String(c[2])
            lw := this.TextSize(gr, fnt, c[1])[1]
            nw := this.TextSize(gr, fnt, n)[1]
            cw := lw + nw + 36 * s
            on := (i = st.sel)
            this.FillRR(gr, x, 0, cw, cx.h, cx.h / 2, i = st.hot ? (on ? Th.c.hoverSelected : Th.c.hoverFill) : (on ? Th.c.sel : Th.c.card))
            this.StrokeRR(gr, x + 0.5, 0.5, cw - 1, cx.h - 1, cx.h / 2, on ? Th.c.acc : Th.c.line, 1)
            this.TextAt(gr, fnt, c[1], x + 14 * s, cx.h, on ? Th.c.hi : Th.c.txt2)
            this.TextAt(gr, fnt, n, x + 14 * s + lw + 8 * s, cx.h, on ? Th.c.accL : Th.c.dim2)
            st.rects.Push([x, cw])
            x += cw + 6 * s
        }
    }

    static GridTop := 194, GridGutter := 14

    static GridHeight(s, nRest) {
        rows := (nRest + 2) // 3
        return (this.GridTop - 8 + rows * 46) * s
    }

    static GridRects(w, h, s, nRest, off := 0) {
        out := []
        w -= this.GridGutter * s
        gap := 12 * s
        cw := (w - 2 * gap) / 3
        loop 3
            out.Push([(A_Index - 1) * (cw + gap), 0, cw, 150 * s])
        rows := (nRest + 2) // 3
        if !rows
            return out
        pitch := (Max(h, this.GridHeight(s, nRest)) - (this.GridTop - 8) * s) / rows
        loop nRest {
            i := A_Index - 1
            row := i // 3
            cols := Min(3, nRest - row * 3)
            tw := (w - (cols - 1) * 8 * s) / cols
            out.Push([Mod(i, 3) * (tw + 8 * s), this.GridTop * s + row * pitch - off, tw, pitch - 8 * s])
        }
        return out
    }

    static SectionIcon(gr, cat, x, y, size, col, p) {
        name := HsCatIcon(cat)
        if p <= 0 || p >= 1
            return this.Icon(gr, name, x, y, size, col, Th.c.card)

        pulse := Sin(3.14159265 * p)
        swing := Sin(6.28318531 * p) * pulse
        dx := 0, dy := 0, angle := 0, sx := 1, sy := 1
        switch name {
            case "star":
                angle := 19 * swing
                sx := sy := 1 + 0.18 * pulse
            case "pin":
                dy := -0.21 * pulse
            case "shield":
                dy := 0.08 * swing
                sx := sy := 1 + 0.13 * pulse
            case "term":
                dx := 0.14 * pulse
            case "msg":
                dy := -0.10 * pulse
                sx := sy := 1 + 0.15 * pulse
            case "headset":
                angle := 16 * swing
            case "ev":
                if cat = "Репорты"
                    sx := sy := 1 + 0.14 * swing ** 2
                else
                    angle := 14 * pulse, dy := -0.12 * pulse
            case "book":
                sx := 1 + 0.2 * pulse
            case "ticket":
                angle := -15 * pulse, dx := 0.08 * pulse
            case "car":
                dx := -0.18 * swing
            case "briefcase":
                angle := -12 * swing, dy := -0.13 * pulse
            case "skill":
                dy := -0.16 * pulse, sy := 1 + 0.14 * pulse
            default:
                angle := -9 * pulse, sx := sy := 1 + 0.1 * pulse
        }
        state := 0
        DllCall("gdiplus\GdipSaveGraphics", "Ptr", gr, "UInt*", &state)
        try {
            DllCall("gdiplus\GdipTranslateWorldTransform", "Ptr", gr, "Float", x + size * (0.5 + dx), "Float", y + size * (0.5 + dy), "Int", 0)
            DllCall("gdiplus\GdipRotateWorldTransform", "Ptr", gr, "Float", angle, "Int", 0)
            DllCall("gdiplus\GdipScaleWorldTransform", "Ptr", gr, "Float", sx, "Float", sy, "Int", 0)
            this.Icon(gr, name, -size/2, -size/2, size, col, Th.c.card)
        } finally DllCall("gdiplus\GdipRestoreGraphics", "Ptr", gr, "UInt", state)
    }

    static GridBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawGrid(cx, st))

    static DrawGrid(cx, st) {
        s := cx.s
        gr := cx.gr
        total := this.GridHeight(s, st.rest.Length)
        st.off := Min(Max(st.off, 0), Max(0, total - cx.h))
        rc := this.GridRects(cx.w, cx.h, s, st.rest.Length, st.off)
        fl := this.F(cx, 11, true)
        this.TextAtY(gr, fl, "Все разделы", 2 * s, 160 * s, 26 * s, Th.c.dim2)
        for i, sc in st.top {
            r := rc[i]
            col := HsCatColor(sc[1])
            hot := (i = st.hot)
            this.FillRR(gr, r[1], r[2], r[3], r[4], 14 * s, hot ? Th.c.field : Th.c.card)
            this.ClipRect(gr, r[1], r[2], r[3], 3 * s)
            this.FillRR(gr, r[1], r[2], r[3], r[4], 14 * s, col)
            this.ClipOff(gr)
            this.StrokeRR(gr, r[1] + 0.5, r[2] + 0.5, r[3] - 1, r[4] - 1, 14 * s, hot ? ((col & 0xFFFFFF) | 0x99000000) : Th.c.line, 1)
            this.FillRR(gr, r[1] + 16 * s, r[2] + 17 * s, 34 * s, 34 * s, 10 * s, (col & 0xFFFFFF) | 0x33000000)
            this.SectionIcon(gr, sc[1], r[1] + 24 * s, r[2] + 25 * s, 18 * s, col, st.phases.Get(i, 0))
            pct := (st.total > 0) ? Round(sc[2] * 100 / st.total) : 0
            this.TextRY(gr, cx.fs, pct "%", r[1] + r[3] - 16 * s, r[2] + 17 * s, 34 * s, Th.c.dim)
            this.TextAtY(gr, this.F(cx, 32, true), String(sc[2]), r[1] + 16 * s, r[2] + 58 * s, 44 * s, Th.c.txt)
            this.TextAtY(gr, this.F(cx, 15), this.Fit(gr, this.F(cx, 15), sc[1], r[3] - 32 * s), r[1] + 16 * s, r[2] + 96 * s, 28 * s, Th.c.txt2)
            bw := r[3] - 32 * s
            this.FillRR(gr, r[1] + 16 * s, r[2] + 135 * s, bw, 5 * s, 2.5 * s, Th.c.line2)
            share := (st.total > 0) ? Min(1, sc[2] / st.total * 2.4) : 0
            if share > 0
                this.FillRR(gr, r[1] + 16 * s, r[2] + 135 * s, Max(bw * share, 5 * s), 5 * s, 2.5 * s, col)
        }
        top := this.GridTop * s
        this.ClipRect(gr, 0, top, cx.w, cx.h - top)
        for j, sc in st.rest {
            i := j + 3
            r := rc[i]
            if r[2] + r[4] <= top || r[2] >= cx.h
                continue
            col := HsCatColor(sc[1])
            hot := (i = st.hot)
            this.FillRR(gr, r[1], r[2], r[3], r[4], 12 * s, hot ? Th.c.field : Th.c.card)
            this.StrokeRR(gr, r[1] + 0.5, r[2] + 0.5, r[3] - 1, r[4] - 1, 12 * s, hot ? ((col & 0xFFFFFF) | 0x99000000) : Th.c.line, 1)
            isz := Min(28 * s, r[4] - 16 * s)
            iy := r[2] + (r[4] - isz) / 2
            this.FillRR(gr, r[1] + 12 * s, iy, isz, isz, 8 * s, (col & 0xFFFFFF) | 0x33000000)
            this.SectionIcon(gr, sc[1], r[1] + 12 * s + (isz - 16 * s) / 2, iy + (isz - 16 * s) / 2, 16 * s, col, st.phases.Get(i, 0))
            cnt := String(sc[2])
            cw := this.TextSize(gr, cx.fs, cnt)[1]
            this.TextRY(gr, cx.fs, cnt, r[1] + r[3] - 14 * s, r[2], r[4], Th.c.dim)
            nx := r[1] + 12 * s + isz + 12 * s
            this.TextAtY(gr, this.F(cx, 14), this.Fit(gr, this.F(cx, 14), sc[1], r[1] + r[3] - 14 * s - cw - 8 * s - nx), nx, r[2], r[4], Th.c.txt)
        }
        this.ClipOff(gr)
        this.DrawListBar(cx, st.off, total, 0, 6, false, top)
    }

    static ListBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawList(cx, st))

    static DrawList(cx, st) {
        s := cx.s
        gr := cx.gr
        this.CardBase(cx)
        ents := st.ents
        if ents.Length = 0 {
            this.TextIn(gr, cx.fm, st.msg, 0, 0, cx.w, cx.h, Th.c.dim2)
            return
        }
        this.ClipRect(gr, 1, 6 * s, cx.w - 2, cx.h - 12 * s)
        for i, e in ents {
            y := e.y * s - st.off
            if y + e.h * s < 0
                continue
            if y > cx.h
                break
            if e.hdr {
                this.TextAtY(gr, this.F(cx, 11, true), e.cat, 20 * s, y, e.h * s, Th.c.dim)
                this.TextRY(gr, this.F(cx, 12), String(e.n), cx.w - 22 * s, y, e.h * s, Th.c.dim)
            } else
                this.ListRow(cx, e.it, y, i = st.hot, e.it.idx = st.sel, st.terms, st.HasProp("edit") && st.edit)
        }
        this.ClipOff(gr)
        total := st.total * s
        this.DrawListBar(cx, st.off, total, 8, 7, st.sb)
    }

    static ListRow(cx, it, y, hot, sel, terms, edit := false) {
        s := cx.s
        gr := cx.gr
        x := 8 * s
        w := cx.w - 16 * s
        h := 53 * s
        if sel {
            this.FillRR(gr, x, y, w, h, 10 * s, Th.c.sel)
            this.FillRR(gr, x, y + 8 * s, 3 * s, h - 16 * s, 1.5 * s, Th.c.acc)
        } else if hot
            this.FillRR(gr, x, y, w, h, 10 * s, Th.c.field)
        col := HsCatColor(it.cat)
        isz := 28 * s
        iy := y + (h - isz) / 2
        this.FillRR(gr, x + 12 * s, iy, isz, isz, 8 * s, (col & 0xFFFFFF) | 0x33000000)
        this.Icon(gr, HsCatIcon(it.cat), x + 12 * s + 6 * s, iy + 6 * s, 16 * s, col, Th.c.card, 1.7)
        tx := x + 50 * s
        fb := this.F(cx, 12, true)
        right := w - 40 * s
        trig := this.Fit(gr, fb, it.trig, right - 20 * s - (edit ? 80 * s : 0))
        kw := Max(30 * s, this.TextSize(gr, fb, trig)[1] + 16 * s)
        dim := edit && it.off
        this.Cap(cx, tx, y + 8 * s, kw, 17 * s, trig, fb, false, dim ? Th.c.dim2 : Th.c.txt, terms)
        pv := this.Fit(gr, cx.fs, RegExReplace(Fill(it.fn ? it.txt : GenderReply(it)), "\s+", " "), right - 14 * s)
        this.TextHl(gr, this.F(cx, 12), pv, tx, y + 29 * s, terms, dim ? 0xFF6A6A6A : sel ? Th.c.txt2 : Th.c.dim)
        sx := x + w - 20 * s
        if edit {
            ix := x + w - 30 * s
            if hot || sel
                this.Icon(gr, "pencil", ix, y + 8 * s, 16 * s, sel ? Th.c.accL : Th.c.dim2, Th.c.card, 1.6)
            if it.tag != ""
                this.TextRY(gr, this.F(cx, 10, true), it.tag, ix - 6 * s, y + 8 * s, 17 * s, it.tagcol)
            return
        }
        if Cfg.IsFav(it)
            this.Star(gr, sx, y + h / 2, 7.5 * s, 0xFFFACC15, true)
        else if hot || sel
            this.Star(gr, sx, y + h / 2, 7.5 * s, 0xFF5A5A5A, false, 1.3 * s)
    }

    static DetBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawDet(cx, st))

    static DrawDet(cx, st) {
        s := cx.s
        gr := cx.gr
        this.CardBase(cx)
        it := st.it
        if !IsObject(it) {
            this.TextIn(gr, cx.fs, "Выберите запись из списка", 0, 0, cx.w, cx.h - 60 * s, 0xFF6A6A6A)
            return
        }
        pad := 18 * s
        fbig := this.F(cx, 18, true)
        trig := this.Fit(gr, fbig, it.trig, cx.w - 2 * pad - 110 * s)
        kw := Max(40 * s, this.TextSize(gr, fbig, trig)[1] + 32 * s)
        this.Cap(cx, pad, 20 * s, kw, 34 * s, trig, fbig)
        if st.showCat {
            col := HsCatColor(it.cat)
            fb := this.F(cx, 12, true)
            avail := cx.w - pad - (pad + kw + 10 * s)
            lab := this.Fit(gr, fb, it.cat, avail - 22 * s)
            bw := this.TextSize(gr, fb, lab)[1] + 24 * s
            bx := cx.w - pad - bw
            this.FillRR(gr, bx, 27 * s, bw, 22 * s, 11 * s, (col & 0xFFFFFF) | 0x26000000)
            this.TextIn(gr, fb, lab, bx, 27 * s, bw, 22 * s, col)
        }
        this.Icon(gr, "play", pad, 72 * s, 14 * s, it.sendNow ? 0xFF34D399 : Th.c.dim2, Th.c.card, 1.5)
        this.TextAtY(gr, this.F(cx, 11, true), "Полный текст", pad + 22 * s, 68 * s, 22 * s, Th.c.dim2)
        by := 92 * s, bh := cx.h - by - 52 * s
        this.FillRR(gr, pad, by, cx.w - 2 * pad, bh, 10 * s, Th.c.field)
        this.StrokeRR(gr, pad + 0.5, by + 0.5, cx.w - 2 * pad - 1, bh - 1, 10 * s, Th.c.line2, 1)
        ft := this.F(cx, 14)
        iw := cx.w - 2 * pad - 24 * s
        lines := this.Wrap(gr, ft, st.text, iw)
        if lines.Length = 0
            lines.Push(" ")
        step := 20 * s
        maxL := Max(1, Floor((bh - 20 * s) / step))
        cut := lines.Length > maxL
        n := cut ? maxL : lines.Length
        y := by + 10 * s
        loop n {
            ln := lines[A_Index]
            if cut && A_Index = n
                ln := this.Fit(gr, ft, ln "…", iw)
            this.TextHl(gr, ft, ln, pad + 12 * s, y, st.terms, Th.c.txt)
            y += step
        }
        len := StrLen(st.text)
        fs := this.F(cx, 12)
        fw := this.F(cx, 13)
        iy := by + bh + 14 * s
        x := pad
        lab := "Длина:"
        this.TextAtY(gr, fs, lab, x, iy, 20 * s, Th.c.dim)
        x += this.TextSize(gr, fs, lab)[1] + 4 * s
        val := len " сим."
        this.TextAtY(gr, fw, val, x, iy, 20 * s, Th.c.txt)
        x += this.TextSize(gr, fw, val)[1] + 22 * s
        if st.alt != "" && x < cx.w - pad - 40 * s {
            lab := "Раскладка:"
            this.TextAtY(gr, fs, lab, x, iy, 20 * s, Th.c.dim)
            x += this.TextSize(gr, fs, lab)[1] + 4 * s
            this.TextAtY(gr, fw, this.Fit(gr, fw, st.alt, cx.w - pad - x), x, iy, 20 * s, Th.c.txt)
        }
    }

    static HintsBitmap(w, h, lab := "копировать") => this.Render(w, h, (cx) => Gfx.DrawHints(cx, lab), Th.c.bar)

    static DrawHints(cx, lab := "копировать") {
        s := cx.s
        gr := cx.gr
        fb := this.F(cx, 11, true)
        ft := this.F(cx, 13)
        x := 24 * s
        y := (cx.h - 19 * s) / 2
        items := [[["up", "down"], "выбор"], [["enter"], lab], [["Tab"], "фильтр"], [["Esc"], "назад"]]
        for it in items {
            for k in it[1] {
                cw := (k = "up" || k = "down") ? 20 * s : (k = "enter") ? 26 * s : this.TextSize(gr, fb, k)[1] + 14 * s
                this.Cap(cx, x, y, cw, 16 * s, "", fb)
                if k = "up" || k = "down" || k = "enter"
                    this.Arrow(gr, x + cw / 2, y + 8 * s, k, 8 * s, Th.c.txt, 1.3 * s)
                else
                    this.TextIn(gr, fb, k, x, y, cw, 16 * s, Th.c.txt)
                x += cw + 4 * s
            }
            x += 4 * s
            this.TextAtY(gr, ft, it[2], x, y - 2 * s, 20 * s, Th.c.dim)
            x += this.TextSize(gr, ft, it[2])[1] + 26 * s
        }
    }

    static TrgHeadBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawTrgHead(cx, st))

    static DrawTrgHead(cx, st) {
        s := cx.s
        gr := cx.gr
        if st.part = "sub" {
            this.TextAtY(gr, this.F(cx, 13), st.sub, 2 * s, 0, cx.h, Th.c.dim)
            return
        }
        ft := this.F(cx, 21, true)
        if st.back {
            this.TextAtY(gr, this.F(cx, 12), this.Fit(gr, this.F(cx, 12), st.crumb, cx.w - 4 * s), 2 * s, 4 * s, 16 * s, Th.c.dim2)
            this.Icon(gr, "back", 0, 22 * s, 24 * s, Th.c.hi, Th.c.bg, 2)
        }
        x := (st.back ? 30 : 2) * s
        reserve := st.HasProp("helpX") ? 34 : 4
        title := this.Fit(gr, ft, st.title, cx.w - x - reserve*s)
        this.TextAtY(gr, ft, title, x, (st.back ? 18 : 12)*s, 32*s, Th.c.hi)
        if st.HasProp("helpX")
            st.helpX := Round((x + this.TextSize(gr, ft, title)[1])/s) + 8
    }

    static TrgBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawTrg(cx, st), Th.c.bg)

    static DrawTrg(cx, st) {
        s := cx.s
        gr := cx.gr
        st.rects := []
        st.stars := []
        st.chipRects := []
        gap := 14 * s
        cw := (cx.w - this.GridGutter * s - 2 * gap) / 3
        if st.mode = "tiles"
            this.DrawTrgTiles(cx, st, cw, gap)
        else
            this.DrawTrgCards(cx, st, cw, gap)
    }

    static DrawTrgTiles(cx, st, cw, gap) {
        s := cx.s
        gr := cx.gr
        thh := 82 * s
        rows := (st.tiles.Length + 2) // 3
        total := Max(0, rows * (thh + gap) - gap)
        st.total := total
        st.maxOff := Max(0, total - cx.h)
        off := Min(Max(st.off, 0), st.maxOff)
        st.off := off
        for i, t in st.tiles {
            col := HsCatColor(t[1])
            x := Mod(i - 1, 3) * (cw + gap)
            y := ((i - 1) // 3) * (thh + gap) - off
            st.rects.Push([x, y, cw, thh])
            if y + thh < 0 || y > cx.h
                continue
            hot := (i = st.hot)
            this.FillRR(gr, x, y, cw, thh, 14 * s, hot ? Th.c.field : Th.c.card)
            if i = st.sel
                this.StrokeRR(gr, x + 0.75, y + 0.75, cw - 1.5, thh - 1.5, 14 * s, Th.c.acc, 1.5)
            else
                this.StrokeRR(gr, x + 0.5, y + 0.5, cw - 1, thh - 1, 14 * s, hot ? ((col & 0xFFFFFF) | 0x99000000) : Th.c.line, 1)
            bx := x + 16 * s
            by := y + (thh - 42 * s) / 2
            this.FillRR(gr, bx, by, 42 * s, 42 * s, 12 * s, (col & 0xFFFFFF) | 0x33000000)
            this.SectionIcon(gr, t[1], bx + 10 * s, by + 10 * s, 22 * s, col, st.phases.Get(i, 0))
            nx := bx + 42 * s + 14 * s
            fn := this.F(cx, 16, true)
            this.TextAtY(gr, fn, this.Fit(gr, fn, TrgPage.Short(t[1]), x + cw - 12 * s - nx), nx, y + 14 * s, 26 * s, Th.c.hi)
            this.TextAtY(gr, this.F(cx, 12), t[2] " " Plural(t[2], "триггер", "триггера", "триггеров"), nx, y + 42 * s, 22 * s, Th.c.dim)
        }
        this.TrgScroll(cx, st, total)
    }

    static DrawTrgCards(cx, st, cw, gap) {
        s := cx.s
        gr := cx.gr
        ch := 128 * s
        top := 44 * s
        n := st.cards.Length
        multi := st.HasOwnProp("multi") && st.multi
        items := n + !(st.picking || multi)
        rows := (items + 2) // 3
        total := top + rows * (ch + gap) + 18 * s
        st.total := total
        st.maxOff := Max(0, total - cx.h)
        off := Min(Max(st.off, 0), st.maxOff)
        st.off := off
        this.ClipRect(gr, 0, 38 * s, cx.w, cx.h - 38 * s)
        loop items {
            i := A_Index
            x := Mod(i - 1, 3) * (cw + gap)
            y := top + ((i - 1) // 3) * (ch + gap) - off
            st.rects.Push([x, y, cw, ch])
            st.stars.Push(i <= n ? [x + cw - 38 * s, y + 8 * s, 30 * s, 30 * s] : 0)
            if y + ch < 38 * s || y > cx.h
                continue
            hot := (i = st.hot)
            if i > n {
                this.FillRR(gr, x, y, cw, ch, 14 * s, hot ? Th.c.sel : Th.c.bg)
                this.StrokeRR(gr, x + 0.75, y + 0.75, cw - 1.5, ch - 1.5, 14 * s, Th.c.acc, 1.5, true)
                if i = st.sel
                    this.StrokeRR(gr, x + 2, y + 2, cw - 4, ch - 4, 12 * s, Th.c.acc, 1)
                this.Icon(gr, "plus", x + cw / 2 - 17 * s, y + 24 * s, 34 * s, Th.c.acc, Th.c.bg, 1.6)
                this.TextIn(gr, this.F(cx, 13, true), "Создать триггер", x, y + 74 * s, cw, 26 * s, Th.c.accL)
                continue
            }
            it := st.cards[i]
            checked := multi && st.marked.Has(it.uid)
            this.FillRR(gr, x, y, cw, ch, 14 * s, (checked || it = st.linked) ? Th.c.sel : (hot ? Th.c.field : Th.c.card))
            if checked || i = st.sel
                this.StrokeRR(gr, x + 0.75, y + 0.75, cw - 1.5, ch - 1.5, 14 * s, Th.c.acc, 1.5)
            else
                this.StrokeRR(gr, x + 0.5, y + 0.5, cw - 1, ch - 1, 14 * s, hot ? Th.c.line2 : Th.c.line, 1)
            fb := this.F(cx, 13, true)
            lab := this.Fit(gr, fb, it.trig, cw - 110 * s)
            lw := this.TextSize(gr, fb, lab)[1] + 22 * s
            this.FillRR(gr, x + 14 * s, y + 12 * s, lw, 26 * s, 8 * s, hot ? Th.c.card : Th.c.field)
            this.TextIn(gr, fb, lab, x + 14 * s, y + 12 * s, lw, 26 * s, Th.c.hi)
            tag := it.off ? "Выкл" : it.custom ? "Свой" : TrgStore.Kind(it) = "mod" ? "Изм." : ""
            if tag != "" {
                tc := it.off ? Th.c.dim2 : it.custom ? 0xFF34D399 : 0xFFFBBF24
                this.TextAtY(gr, this.F(cx, 10, true), tag, x + 14 * s + lw + 8 * s, y + 12 * s, 26 * s, tc)
            }
            sr := st.stars[i]
            this.Icon(gr, "play", sr[1] - 25 * s, sr[2] + 8 * s, 14 * s, it.sendNow ? 0xFF34D399 : Th.c.dim2, Th.c.card, 1.5)
            if st.favs.Has(it.cat "|" it.trig)
                this.Star(gr, sr[1] + 15 * s, sr[2] + 15 * s, 7.5 * s, 0xFFFACC15, true)
            else
                this.Star(gr, sr[1] + 15 * s, sr[2] + 15 * s, 7.5 * s, (i = st.hot && st.hotStar) ? Th.c.hi : Th.c.dim2, false, 1.3 * s)
            ft := this.F(cx, 12)
            lines := this.Wrap(gr, ft, it.fn ? it.txt : GenderReply(it), cw - 28 * s)
            ty := y + 46 * s
            loop Min(2, lines.Length) {
                ln := lines[A_Index]
                if A_Index = 2 && lines.Length > 2
                    ln := this.Fit(gr, ft, ln " …", cw - 28 * s)
                this.TextAtY(gr, ft, ln, x + 14 * s, ty + (A_Index - 1) * 19 * s, 19 * s, it.off ? Th.c.dim2 : Th.c.dimL)
            }
            fs := this.F(cx, 11)
            meta := StrLen(it.txt) " симв."
            alt := it.alt
            if alt != "" && alt !== it.trig
                meta .= " · " alt
            this.TextAtY(gr, fs, this.Fit(gr, fs, meta, cw - 110 * s), x + 14 * s, y + ch - 30 * s, 22 * s, Th.c.dim2)
            this.TextRY(gr, this.F(cx, 12), multi ? (checked ? "✓ Выбран" : "Выбрать") : st.picking ? "Выбрать →" : "Изменить →", x + cw - 14 * s, y + ch - 30 * s, 22 * s, hot ? Th.c.hi : Th.c.accL)
        }
        this.TextAtY(gr, this.F(cx, 11), "Показано " n " из " st.all, 2 * s, top + rows * (ch + gap) - off - 4 * s, 22 * s, Th.c.dim2)
        this.ClipOff(gr)
        this.Rect(gr, 0, 0, cx.w, 38 * s, Th.c.bg)
        fnt := this.F(cx, 12)
        x := 0
        chh := 28 * s
        for i, c in st.chips {
            num := String(c[2])
            lw := this.TextSize(gr, fnt, c[1])[1]
            nw := this.TextSize(gr, fnt, num)[1]
            w := lw + nw + 28 * s
            on := (i = st.chipSel)
            hv := (i = st.hotChip)
            this.FillRR(gr, x, 0, w, chh, chh / 2, on ? Th.c.sel : (hv ? Th.c.field : Th.c.card))
            this.StrokeRR(gr, x + 0.5, 0.5, w - 1, chh - 1, chh / 2, on ? Th.c.acc : Th.c.line, 1)
            this.TextAtY(gr, fnt, c[1], x + 10 * s, 0, chh, on ? Th.c.hi : Th.c.txt2)
            this.TextAtY(gr, fnt, num, x + 10 * s + lw + 6 * s, 0, chh, on ? Th.c.accL : Th.c.dim2)
            st.chipRects.Push([x, 0, w, chh])
            x += w + 6 * s
        }
        this.TrgScroll(cx, st, total)
    }

    static TrgScroll(cx, st, total) {
        s := cx.s
        if total <= cx.h
            return
        y0 := (st.mode = "cards") ? 44 * s : 8 * s
        vh := cx.h - y0 - 6 * s
        this.FillRR(cx.gr, cx.w - 6 * s, y0, 3 * s, vh, 1.5 * s, Th.c.field)
        thh := Max(28 * s, vh * cx.h / total)
        ty := y0 + (vh - thh) * st.off / (total - cx.h)
        this.FillRR(cx.gr, cx.w - 6 * s, ty, 3 * s, thh, 1.5 * s, Th.c.line2)
    }

    static DropBitmap(w, h, hot, file, cnt) => this.Render(w, h, (cx) => Gfx.DrawDrop(cx, hot, file, cnt), Th.c.card)

    static DrawDrop(cx, hot, file, cnt) {
        s := cx.s
        gr := cx.gr
        if file = "" {
            this.FillRR(gr, 0, 0, cx.w, cx.h, 14 * s, hot ? Th.c.selC : Th.c.card)
            this.StrokeRR(gr, 1, 1, cx.w - 2, cx.h - 2, 14 * s, Th.c.acc, 1.5, true)
            this.Icon(gr, "upload", cx.w / 2 - 20 * s, 16 * s, 40 * s, Th.c.acc, Th.c.card, 1.6)
            this.TextIn(gr, this.F(cx, 13), "Перетащи файл сюда или выбери на компьютере", 0, cx.h - 38 * s, cx.w, 24 * s, Th.c.txt2)
            return
        }
        this.CardBase(cx, 12, Th.c.field)
        this.Icon(gr, "check", 14 * s, (cx.h - 18 * s) / 2, 18 * s, 0xFF3FB950, Th.c.field, 2.2)
        fn := this.F(cx, 13)
        this.TextAt(gr, fn, this.Fit(gr, fn, file, cx.w - 190 * s), 42 * s, cx.h, Th.c.hi)
        lab := cnt " " Plural(cnt, "триггер", "триггера", "триггеров")
        this.TextRY(gr, this.F(cx, 12), lab, cx.w - 14 * s, 0, cx.h, Th.c.dim)
    }

    static ThemesBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawThemes(cx, st), Th.c.bg)

    static ThemePrev(gr, s, px, py, pw, ph, pal) {
        this.FillRR(gr, px, py, pw, ph, 9 * s, pal.bg)
        this.ClipRect(gr, px, py, 24 * s, ph)
        this.FillRR(gr, px, py, 40 * s, ph, 9 * s, pal.side)
        this.ClipOff(gr)
        this.FillRR(gr, px + 6 * s, py + 9 * s, 12 * s, 5 * s, 2.5 * s, pal.acc)
        this.FillRR(gr, px + 6 * s, py + 19 * s, 12 * s, 4 * s, 2 * s, pal.line2)
        this.FillRR(gr, px + 6 * s, py + 28 * s, 12 * s, 4 * s, 2 * s, pal.line2)
        this.StrokeRR(gr, px + 0.5, py + 0.5, pw - 1, ph - 1, 9 * s, pal.line, 1)
        this.FillRR(gr, px + 30 * s, py + 8 * s, 40 * s, 5 * s, 2.5 * s, pal.line2)
        this.FillEllipse(gr, px + pw - 14 * s, py + 7 * s, 6 * s, pal.acc)
        bw := (pw - 30 * s - 18 * s) / 2
        this.FillRR(gr, px + 30 * s, py + 20 * s, bw, 34 * s, 6 * s, pal.card)
        this.StrokeRR(gr, px + 30.5 * s, py + 20.5 * s, bw - 1, 34 * s - 1, 6 * s, pal.line, 1)
        this.FillRR(gr, px + 38 * s, py + 46 * s, bw - 16 * s, 3 * s, 1.5 * s, pal.acc)
        this.FillRR(gr, px + 30 * s + bw + 8 * s, py + 20 * s, bw, 34 * s, 6 * s, pal.card)
        this.StrokeRR(gr, px + 30.5 * s + bw + 8 * s, py + 20.5 * s, bw - 1, 34 * s - 1, 6 * s, pal.line, 1)
    }

    static ThemeMockBitmap(w, h, pal, bg, name := "") => this.Render(w, h, (cx) => Gfx.ThemeMock(cx, 0, 0, cx.w, cx.h, pal, name), bg)

    static ThemeMock(cx, x, y, w, h, pal, name) {
        s := cx.s
        gr := cx.gr
        r := 10 * s
        hh := 24 * s, fh := 18 * s, sw := 84 * s
        f75 := this.F(cx, 7.5), f8 := this.F(cx, 8), f8b := this.F(cx, 8, true)
        f9b := this.F(cx, 9, true), f12b := this.F(cx, 12, true)

        this.FillRR(gr, x, y, w, h, r, pal.bg)
        this.ClipRect(gr, x, y, w, hh)
        this.FillRR(gr, x, y, w, hh + 24 * s, r, pal.bar)
        this.ClipOff(gr)
        this.ClipRect(gr, x, y + h - fh, w, fh)
        this.FillRR(gr, x, y + h - fh - 24 * s, w, fh + 24 * s, r, pal.bar)
        this.ClipOff(gr)
        this.Rect(gr, x, y + hh - 1 * s, w, 1 * s, pal.line0)
        this.Rect(gr, x, y + h - fh, w, 1 * s, pal.line0)

        pts := this.Scl([25, 13, 16, 25, 23, 25, 22, 33, 31, 21, 24, 21], x + 3 * s, y, s * 0.52)
        this.FillPoly(gr, pts, pal.logo)
        this.TextAtY(gr, f9b, "MJBinder", x + 26 * s, y, hh, pal.hi)
        this.FillEllipse(gr, x + w - 32 * s, y + 9 * s, 6 * s, pal.line2)
        this.FillEllipse(gr, x + w - 18 * s, y + 9 * s, 6 * s, pal.line2)

        this.Rect(gr, x, y + hh, sw, h - hh - fh, pal.side)
        this.Rect(gr, x + sw, y + hh, 1 * s, h - hh - fh, pal.line0)
        labels := ["Главная", "Настройки", "Ивенты", "Темы"]
        for i, lbl in labels {
            iy := y + hh + 8 * s + (i - 1) * 19 * s
            act := (i = 1)
            if act
                this.FillRR(gr, x + 6 * s, iy, sw - 12 * s, 16 * s, 5 * s, pal.sel)
            this.FillRR(gr, x + 13 * s, iy + 4.5 * s, 7 * s, 7 * s, 2 * s, act ? pal.acc : pal.dim2)
            this.TextAtY(gr, f8, lbl, x + 25 * s, iy, 16 * s, act ? pal.hi : pal.dimL)
        }


        c0 := x + sw + 14 * s
        cw := w - sw - 28 * s
        empty := (Trim(name) = "")
        nm := empty ? "Название темы" : name
        this.TextXY(gr, f12b, this.Fit(gr, f12b, nm, cw), c0, y + hh + 7 * s, empty ? pal.dim2 : pal.hi)
        this.TextXY(gr, f8, "Так будет выглядеть интерфейс", c0, y + hh + 26 * s, pal.dim)

        cy := y + hh + 46 * s
        ch := 42 * s
        cwid := (cw - 8 * s) / 2

        this.FillRR(gr, c0, cy, cwid, ch, 7 * s, pal.card)
        this.StrokeRR(gr, c0 + 0.5, cy + 0.5, cwid - 1, ch - 1, 7 * s, pal.line, 1)
        this.TextXY(gr, f8, "Сегодня", c0 + 8 * s, cy + 6 * s, pal.dim)
        this.TextXY(gr, f12b, "128", c0 + 8 * s, cy + 16 * s, pal.hi)
        this.FillRR(gr, c0 + 8 * s, cy + 36 * s, cwid - 16 * s, 3 * s, 1.5 * s, pal.line2)
        this.FillRR(gr, c0 + 8 * s, cy + 36 * s, (cwid - 16 * s) * 0.62, 3 * s, 1.5 * s, pal.acc)

        x2 := c0 + cwid + 8 * s
        this.FillRR(gr, x2, cy, cwid, ch, 7 * s, pal.card)
        this.StrokeRR(gr, x2 + 0.5, cy + 0.5, cwid - 1, ch - 1, 7 * s, pal.line, 1)
        this.FillRR(gr, x2 + 8 * s, cy + 7 * s, cwid - 16 * s, 15 * s, 5 * s, pal.acc)
        this.TextIn(gr, f8b, "Применить", x2 + 8 * s, cy + 7 * s, cwid - 16 * s, 15 * s, pal.onacc)
        this.FillRR(gr, x2 + 8 * s, cy + 25 * s, cwid - 16 * s, 12 * s, 5 * s, pal.field)
        this.StrokeRR(gr, x2 + 8.5 * s, cy + 25.5 * s, cwid - 17 * s, 12 * s - 1, 5 * s, pal.line, 1)
        this.TextIn(gr, f8, "Отмена", x2 + 8 * s, cy + 25 * s, cwid - 16 * s, 12 * s, pal.txt2)

        this.TextAtY(gr, f75, "Изменения сохраняются автоматически", c0, y + h - fh, fh, pal.dim2)

        this.StrokeRR(gr, x + 0.5, y + 0.5, w - 1, h - 1, r, pal.line, 1)
    }

    static DrawThemes(cx, st) {
        s := cx.s
        gr := cx.gr
        st.rects := []
        st.dels := []
        st.edits := []
        st.favs := []
        gap := 12 * s
        cw := (cx.w - this.GridGutter * s - 2 * gap) / 3
        chh := 122 * s
        rows := (st.list.Length + 2) // 3
        total := Max(0, rows * (chh + gap) - gap)
        st.total := total
        st.maxOff := Max(0, total - cx.h)
        off := Min(Max(st.off, 0), st.maxOff)
        st.off := off
        for i, d in st.list {
            x := Mod(i - 1, 3) * (cw + gap)
            y := ((i - 1) // 3) * (chh + gap) - off
            st.rects.Push([x, y, cw, chh])
            st.dels.Push(0)
            st.edits.Push(0)
            st.favs.Push(0)
            if y + chh < 0 || y > cx.h
                continue
            pal := Th.Argb(Th.Pal(d))
            act := (d.id = st.active)
            hot := (i = st.hot)
            custom := d.HasProp("custom") && d.custom
            cur := (i = st.sel)
            this.FillRR(gr, x, y, cw, chh, 14 * s, act ? Th.c.sel : ((hot || cur) ? Th.c.field : Th.c.card))
            border := hot ? pal.acc : ((act || cur) ? Th.c.acc : Th.c.line)
            this.StrokeRR(gr, x + 0.75, y + 0.75, cw - 1.5, chh - 1.5, 14 * s, border, (hot || act || cur) ? 1.5 : 1)
            this.ThemePrev(gr, s, x + 10 * s, y + 10 * s, cw - 20 * s, 62 * s, pal)
            isFav := ThemeFav(d.id)
            fd := 26 * s
            fr := [x + cw - 18 * s - fd, y + 16 * s, fd, fd]
            st.favs[i] := fr
            this.FillEllipse(gr, fr[1], fr[2], fd, (i = st.hotFav) ? 0xCC000000 : 0x99000000)
            if isFav
                this.Star(gr, fr[1] + fd / 2, fr[2] + fd / 2, 7.4 * s, 0xFFFACC15, true)
            else
                this.Star(gr, fr[1] + fd / 2, fr[2] + fd / 2, 7.4 * s, (i = st.hotFav) ? 0xFFFACC15 : 0xFFFFFFFF, false, 1.4 * s)

            ex := x + cw - 36 * s
            if custom && !act {
                dr := [ex, y + 94 * s, 24 * s, 22 * s]
                st.dels[i] := dr
                this.Icon(gr, "trash", dr[1] + 4 * s, dr[2] + 2 * s, 18 * s, (i = st.hotDel) ? 0xFFF87171 : Th.c.dim2, Th.c.card, 1.6)
                ex -= 26 * s
            }
            er := [ex, y + 94 * s, 24 * s, 22 * s]
            st.edits[i] := er
            this.Icon(gr, "pencil", er[1] + 4 * s, er[2] + 2 * s, 18 * s, (i = st.hotEdit) ? Th.c.accL : Th.c.dim2, Th.c.card, 1.6)

            fn := this.F(cx, 15, true)
            fr2 := this.F(cx, 13)
            right := act ? (22 * s + 8 * s) : (this.TextSize(gr, fr2, "Применить")[1] + 8 * s)
            this.TextAtY(gr, fn, this.Fit(gr, fn, d.name, cw - 28 * s - right), x + 14 * s, y + 78 * s, 24 * s, Th.c.hi)
            if act {
                r := 11 * s
                this.FillEllipse(gr, x + cw - 14 * s - 2 * r, y + 78 * s, 2 * r, Th.c.acc)
                this.Icon(gr, "check", x + cw - 14 * s - 2 * r + 4 * s, y + 82 * s, 14 * s, Th.c.onacc, Th.c.acc, 2.2)
            } else
                this.TextRY(gr, fr2, "Применить", x + cw - 14 * s, y + 78 * s, 24 * s, Th.c.accL)

            kind := (d.kind = "light") ? "Светлая" : "Тёмная"
            if d.HasProp("hc") && d.hc
                kind .= " · контраст"
            if custom
                kind .= " · своя"
            else if d.HasProp("edited") && d.edited
                kind .= " · изменена"
            if act
                kind .= " · активна"
            fk := this.F(cx, 12)
            this.TextAtY(gr, fk, this.Fit(gr, fk, kind, er[1] - 6 * s - (x + 14 * s)), x + 14 * s, y + 98 * s, 18 * s, act ? Th.c.accL : Th.c.dim)
        }
        this.DrawListBar(cx, st.off, total, 4, 6)
    }

    static LoginChipsBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawLoginChips(cx, st), Th.c.card)

    static DrawLoginChips(cx, st) {
        s := cx.s
        gr := cx.gr
        st.rects := []
        st.cut := []
        ft := this.F(cx, 12)
        if st.items.Length = 0 {
            st.maxOff := 0
            st.off := 0
            this.TextAtY(gr, ft, "Нет команд - нажми «Изменить», чтобы добавить", 2 * s, 0, 28 * s, Th.c.dim2)
            return
        }
        gap := 8 * s
        aw := cx.w - 8 * s
        ch := 38 * s
        mw := 88 * s
        nat := []
        for it in st.items {
            tw := this.TextSize(gr, ft, it.label)[1]
            nat.Push(Min(aw, Max(mw, tw + 42 * s)))
        }
        rowsArr := []
        cur := []
        rw := 0
        for i, w0 in nat {
            if cur.Length && rw + gap + w0 > aw {
                rowsArr.Push(cur)
                cur := []
                rw := 0
            }
            rw += (cur.Length ? gap : 0) + w0
            cur.Push(i)
        }
        if cur.Length
            rowsArr.Push(cur)
        lay := []
        lay.Length := st.items.Length
        for r, idxs in rowsArr {
            sum := 0
            for i in idxs
                sum += nat[i]
            used := sum + gap * (idxs.Length - 1)
            grow := 0
            if (r < rowsArr.Length || idxs.Length > 1) && used / aw >= 0.72 && used < aw
                grow := (aw - used) / idxs.Length
            x := 0
            for i in idxs {
                w1 := nat[i] + grow
                lay[i] := [r - 1, x, w1]
                x += w1 + gap
            }
        }
        rows := rowsArr.Length
        total := rows * (ch + gap) - gap
        st.maxOff := Max(0, total - cx.h)
        off := Min(Max(st.off, 0), st.maxOff)
        st.off := off
        for i, it in st.items {
            l := lay[i]
            x := l[2]
            y := l[1] * (ch + gap) - off
            w := l[3]
            st.rects.Push([x, y, w, ch])
            if y + ch < 0 || y > cx.h {
                st.cut.Push(false)
                continue
            }
            on := st.on.Get(it.id, 0) ? true : false
            hot := (i = st.hot)
            this.FillRR(gr, x, y, w, ch, 10 * s, on ? (hot ? Th.c.hoverSelected : Th.c.selB) : (hot ? Th.c.hoverFill : Th.c.field))
            this.StrokeRR(gr, x + 0.5, y + 0.5, w - 1, ch - 1, 10 * s, hot ? Th.c.acc : on ? ((Th.c.acc & 0xFFFFFF) | 0xA6000000) : Th.c.line, 1)
            d := 16 * s
            bx := x + 11 * s
            by := y + (ch - d) / 2
            if on {
                this.FillEllipse(gr, bx, by, d, Th.c.acc)
                this.Line(gr, bx + 4.6 * s, by + 8.4 * s, bx + 7 * s, by + 10.8 * s, 0xFFFFFFFF, 1.8 * s)
                this.Line(gr, bx + 7 * s, by + 10.8 * s, bx + 11.6 * s, by + 5.6 * s, 0xFFFFFFFF, 1.8 * s)
            } else
                this.StrokeEllipse(gr, bx + 0.75 * s, by + 0.75 * s, d - 1.5 * s, Th.c.dim2, 1.5 * s)
            lab := this.Fit(gr, ft, it.label, w - 34 * s - 8 * s)
            st.cut.Push(lab != it.label)
            this.TextAtY(gr, ft, lab, x + 34 * s, y, ch, on ? Th.c.txt : Th.c.dim2)
        }
        if total > cx.h {
            vh := cx.h
            this.FillRR(gr, cx.w - 4 * s, 0, 3 * s, vh, 1.5 * s, Th.c.field)
            thh := Max(24 * s, vh * cx.h / total)
            ty := (vh - thh) * off / (total - cx.h)
            this.FillRR(gr, cx.w - 4 * s, ty, 3 * s, thh, 1.5 * s, Th.c.line2)
        }
    }

    static LoginListBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawLoginList(cx, st), Th.c.card)

    static BindListBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawBindList(cx, st), Th.c.card)

    static BindBarBitmap(w, h, total, visible, off) => this.Render(w, h
        , (cx) => Gfx.DrawBindBar(cx, total, visible, off), Th.c.card)

    static DrawBindBar(cx, total, visible, off) {
        s := cx.s
        x := (cx.w - 3 * s) / 2
        this.FillRR(cx.gr, x, 0, 3 * s, cx.h, 1.5 * s, Th.c.field)
        thumb := Max(24 * s, cx.h * visible / total)
        y := (cx.h - thumb) * off / (total - visible)
        this.FillRR(cx.gr, x, y, 3 * s, thumb, 1.5 * s, Th.c.line2)
    }

    static DrawListBar(cx, off, total, pad := 0, right := 4, hot := false, inset := 0) {
        if total <= cx.h
            return
        s := cx.s, x := cx.w - right * s, top := pad * s
        track := cx.h - inset - 2 * top
        top += inset
        thumb := Max(28 * s, track * (cx.h - inset) / (total - inset))
        y := top + (track - thumb) * off / (total - cx.h)
        this.FillRR(cx.gr, x, top, 3 * s, track, 1.5 * s, Th.c.field)
        this.FillRR(cx.gr, x, y, 3 * s, thumb, 1.5 * s, hot ? Th.c.acc : Th.c.line2)
    }

    static DrawBindList(cx, st) {
        s := cx.s, gr := cx.gr
        st.rects := [], st.dels := [], st.hides := []
        rh := 46 * s, gap := 6 * s, aw := cx.w - 12 * s
        total := Max(0, st.rows.Length * (rh + gap) - gap)
        st.maxOff := Max(0, total - cx.h)
        st.off := Min(Max(st.off, 0), st.maxOff)
        nameFont := this.F(cx, 13, true), cmdFont := this.F(cx, 11)
        for i, r in st.rows {
            y := (i - 1) * (rh + gap) - st.off
            st.rects.Push([0, y, aw, rh])
            st.dels.Push(0)
            st.hides.Push(0)
            if y + rh < 0 || y > cx.h
                continue
            selected := i = st.sel
            bg := selected ? Th.c.sel : (i = st.hot ? Th.c.field : Th.c.card)
            this.FillRR(gr, 0, y, aw, rh, 12 * s, bg)
            this.StrokeRR(gr, 0.5, y + 0.5, aw - 1, rh - 1, 12 * s
                , selected ? Th.c.acc : (i = st.hot ? Th.c.line2 : Th.c.line), 1)
            d := 20 * s
            bx := 14 * s, by := y + (rh - d) / 2
            st.hides[i] := [bx, by, d, d]
            if r.hide
                this.StrokeEllipse(gr, bx + 0.75 * s, by + 0.75 * s, d - 1.5 * s, Th.c.dim2, 1.5 * s)
            else {
                this.FillEllipse(gr, bx, by, d, Th.c.acc)
                this.Line(gr, bx + 5.5 * s, by + 10 * s, bx + 8.5 * s, by + 13 * s, Th.c.onacc, 2 * s)
                this.Line(gr, bx + 8.5 * s, by + 13 * s, bx + 14.5 * s, by + 6.5 * s, Th.c.onacc, 2 * s)
            }
            mode := r.sendNow ? "сразу" : "в чате"
            if r.builtIn
                this.TextRY(gr, cmdFont, "встроенная · " mode, aw - 16 * s, y, rh, Th.c.dim2)
            else {
                dr := [aw - 38 * s, y + 11 * s, 24 * s, 24 * s]
                st.dels[i] := dr
                this.Icon(gr, "trash", dr[1] + 3 * s, dr[2] + 3 * s, 18 * s
                    , (st.hot = i && st.hotKind = "del") ? 0xFFF87171 : Th.c.dim2, bg, 1.6)
                this.TextRY(gr, cmdFont, mode, aw - 54 * s, y, rh, Th.c.dim2)
            }
            maxW := r.builtIn ? aw - 210 * s : aw - 160 * s
            this.TextAtY(gr, nameFont, this.Fit(gr, nameFont, r.name, maxW), 46 * s, y + 3 * s, 22 * s, r.hide ? Th.c.dim : Th.c.hi)
            this.TextAtY(gr, cmdFont, this.Fit(gr, cmdFont, r.cmd, maxW), 46 * s, y + 24 * s, 17 * s, r.hide ? Th.c.dim2 : Th.c.dimL)
        }
        this.DrawListBar(cx, st.off, total)
    }

    static DrawMyBinds(cx, st) {
        s := cx.s, gr := cx.gr
        st.rects := [], st.dels := [], st.togs := []
        gap := 12 * s, pitch := MyBinds.RowPitch * s, rh := pitch - gap
        total := Max(0, Ceil(st.rows.Length / 2) * pitch - gap)
        aw := (cx.w - gap - (total > cx.h ? 10 * s : 0)) / 2
        st.maxOff := Max(0, total - cx.h)
        st.off := Min(Max(st.off, 0), st.maxOff)
        nameFont := this.F(cx, 14, true), subFont := this.F(cx, 12)
        if !st.rows.Length {
            this.TextIn(gr, nameFont, st.emptyText, 0, 90 * s, cx.w, 36 * s, Th.c.dim)
            return
        }
        for i, r in st.rows {
            x := Mod(i - 1, 2) * (aw + gap)
            y := ((i - 1) // 2) * pitch - st.off
            st.rects.Push([x, y, aw, rh])
            st.dels.Push(0)
            st.togs.Push(0)
            if y + rh < 0 || y > cx.h
                continue
            hot := i = st.hot
            bg := hot ? Th.c.field : Th.c.card
            this.FillRR(gr, x, y, aw, rh, 12 * s, bg)
            this.StrokeRR(gr, x + 0.5, y + 0.5, aw - 1, rh - 1, 12 * s, hot ? Th.c.acc : Th.c.line, 1)
            d := 20 * s
            bx := x + 14 * s, by := y + 14 * s
            st.togs[i] := [bx - 4 * s, by - 4 * s, d + 8 * s, d + 8 * s]
            if r.on {
                this.FillEllipse(gr, bx, by, d, Th.c.acc)
                this.Line(gr, bx + 5.5 * s, by + 10 * s, bx + 8.5 * s, by + 13 * s, Th.c.onacc, 2 * s)
                this.Line(gr, bx + 8.5 * s, by + 13 * s, bx + 14.5 * s, by + 6.5 * s, Th.c.onacc, 2 * s)
            } else
                this.StrokeEllipse(gr, bx + 0.75 * s, by + 0.75 * s, d - 1.5 * s, Th.c.dim2, 1.5 * s)
            right := x + aw - 14 * s
            badge := this.F(cx, 12, true)
            key := r.key = "" ? "Без клавиши" : this.Fit(gr, badge, LatinKey.Pretty(r.key), 112 * s)
            kw := this.TextSize(gr, badge, key)[1] + 18 * s
            this.FillRR(gr, right - kw, y + 12 * s, kw, 24 * s, 7 * s, r.key = "" ? Th.c.line : Th.c.acc)
            this.TextIn(gr, badge, key, right - kw, y + 12 * s, kw, 24 * s, r.key = "" ? Th.c.dimL : Th.c.onacc)
            nm := Trim(r.name) = "" ? "Без названия" : r.name
            this.TextAtY(gr, nameFont, this.Fit(gr, nameFont, nm, aw - kw - 68 * s), x + 44 * s, y + 12 * s, 24 * s, r.on ? Th.c.hi : Th.c.dim)
            this.TextAtY(gr, subFont, this.Fit(gr, subFont, st.labels[i], aw - 58 * s), x + 44 * s, y + 39 * s, 20 * s, Th.c.dimL)
            this.Line(gr, bx, y + 65 * s, right, y + 65 * s, Th.c.line, 1)
            n := r.steps.Length
            this.TextAtY(gr, subFont, n " " Plural(n, "шаг", "шага", "шагов"), bx, y + 74 * s, 22 * s, Th.c.txt2)
            if r.report {
                this.FillRR(gr, right - 122 * s, y + 74 * s, 90 * s, 22 * s, 7 * s, Th.c.sel)
                this.TextIn(gr, badge, "+1 репорт", right - 122 * s, y + 74 * s, 90 * s, 22 * s, Th.c.accL)
            }
            if hot {
                st.dels[i] := [right - 22 * s, y + 73 * s, 24 * s, 24 * s]
                this.Icon(gr, "trash", right - 19 * s, y + 76 * s, 18 * s, st.hotKind = "del" ? 0xFFF87171 : Th.c.dimL, bg, 1.6)
            }
        }
        this.DrawListBar(cx, st.off, total)
    }

    static DrawLoginList(cx, st) {
        s := cx.s
        gr := cx.gr
        st.rects := []
        st.edits := []
        st.dels := []
        rh := 46 * s
        gap := 6 * s
        aw := cx.w - 12 * s
        n := st.rows.Length
        total := Max(0, n * (rh + gap) - gap)
        st.maxOff := Max(0, total - cx.h)
        off := Min(Max(st.off, 0), st.maxOff)
        st.off := off
        fnt := this.F(cx, 14)
        fs := this.F(cx, 11)
        for i, r in st.rows {
            y := (i - 1) * (rh + gap) - off
            st.rects.Push([0, y, aw, rh])
            st.edits.Push(0)
            st.dels.Push(0)
            if y + rh < 0 || y > cx.h
                continue
            hot := (i = st.hot)
            on := r.shown
            bg := on ? Th.c.sel : (hot ? Th.c.field : Th.c.card)
            this.FillRR(gr, 0, y, aw, rh, 12 * s, bg)
            if r.id = st.editId
                this.StrokeRR(gr, 1, y + 1, aw - 2, rh - 2, 12 * s, Th.c.accL, 2)
            else
                this.StrokeRR(gr, 0.5, y + 0.5, aw - 1, rh - 1, 12 * s, on ? Th.c.acc : (hot ? Th.c.line2 : Th.c.line), 1)
            d := 20 * s
            bx := 14 * s
            by := y + (rh - d) / 2
            if on {
                this.FillEllipse(gr, bx, by, d, Th.c.acc)
                this.Line(gr, bx + 5.5 * s, by + 10 * s, bx + 8.5 * s, by + 13 * s, Th.c.onacc, 2 * s)
                this.Line(gr, bx + 8.5 * s, by + 13 * s, bx + 14.5 * s, by + 6.5 * s, Th.c.onacc, 2 * s)
            } else
                this.StrokeEllipse(gr, bx + 0.75 * s, by + 0.75 * s, d - 1.5 * s, Th.c.dim2, 1.5 * s)
            right := 16 * s
            if r.custom {
                isz := 18 * s
                dr := [aw - 14 * s - 24 * s, y + (rh - 24 * s) / 2, 24 * s, 24 * s]
                er := [dr[1] - 28 * s, dr[2], 24 * s, 24 * s]
                st.dels[i] := dr
                st.edits[i] := er
                this.Icon(gr, "trash", dr[1] + 3 * s, dr[2] + 3 * s, isz, (st.hotKind = "del" && i = st.hot) ? 0xFFF87171 : Th.c.dim2, bg, 1.6)
                this.Icon(gr, "pencil", er[1] + 3 * s, er[2] + 3 * s, isz, (st.hotKind = "edit" && i = st.hot) ? Th.c.accL : Th.c.dim2, bg, 1.6)
                right := aw - er[1] + 8 * s
            } else {
                this.TextRY(gr, fs, "встроенная", aw - 16 * s, y, rh, Th.c.dim2)
                right := this.TextSize(gr, fs, "встроенная")[1] + 30 * s
            }
            lab := this.Fit(gr, fnt, r.cmd, aw - 50 * s - right)
            this.TextAtY(gr, fnt, lab, 46 * s, y, rh, on ? Th.c.hi : Th.c.dim)
        }
        if n = 0
            this.TextAtY(gr, fnt, "Список пуст", 4 * s, 0, 40 * s, Th.c.dim2)
        this.DrawListBar(cx, off, total)
    }

    static IconPickBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawIconPick(cx, st), Th.c.bg)

    static DrawIconPick(cx, st) {
        s := cx.s
        gr := cx.gr
        st.itemR := []
        st.cellR := []
        lw := 168 * s
        rh := 34 * s
        fn := this.F(cx, 13)
        itemTotal := st.items.Length * (rh + 4 * s) - 4 * s
        st.itemMax := Max(0, itemTotal - cx.h)
        st.itemOff := Min(Max(st.itemOff, 0), st.itemMax)
        this.ClipRect(gr, 0, 0, lw, cx.h)
        for i, it in st.items {
            y := (i - 1) * (rh + 4 * s) - st.itemOff
            if y + rh <= 0 || y >= cx.h
                continue
            on := (i = st.sel)
            hot := (i = st.hotItem)
            st.itemR.Push([i, 0, y, lw, rh])
            bg := on ? Th.c.sel : (hot ? Th.c.field : Th.c.card)
            this.FillRR(gr, 0, y, lw, rh, 10 * s, bg)
            if on
                this.StrokeRR(gr, 0.75, y + 0.75, lw - 1.5, rh - 1.5, 10 * s, Th.c.acc, 1.5)
            this.Icon(gr, st.cur[it[1]], 12 * s, y + (rh - 18 * s) / 2, 18 * s, on ? Th.c.accL : Th.c.dim, bg, 1.8)
            this.TextAtY(gr, fn, this.Fit(gr, fn, it[3], lw - 48 * s), 40 * s, y, rh, on ? Th.c.hi : Th.c.txt2)
        }
        this.ClipOff(gr)
        if st.itemMax > 0 {
            this.FillRR(gr, lw + 7 * s, 0, 3 * s, cx.h, 1.5 * s, Th.c.field)
            thumb := Max(28 * s, cx.h * cx.h / itemTotal)
            this.FillRR(gr, lw + 7 * s, (cx.h - thumb) * st.itemOff / st.itemMax, 3 * s, thumb, 1.5 * s, Th.c.line2)
        }
        gx := lw + 18 * s
        gw := cx.w - gx
        sel := st.items[st.sel]
        this.TextAtY(gr, this.F(cx, 11, true), "Значок для «" sel[3] "»", gx, 0, 20 * s, Th.c.dim2)
        cell := 48 * s
        gap := 8 * s
        cols := Max(1, Floor((gw + gap) / (cell + gap)))
        rows := (st.names.Length + 1 + cols - 1) // cols
        gridTop := 28 * s
        gridH := cx.h - gridTop
        gridTotal := rows * (cell + gap) - gap
        st.iconMax := Max(0, gridTotal - gridH)
        st.iconOff := Min(Max(st.iconOff, 0), st.iconMax)
        curIc := st.cur[sel[1]]
        this.ClipRect(gr, gx, gridTop, gw, gridH)
        for i, n in st.names {
            x := gx + Mod(i - 1, cols) * (cell + gap)
            y := gridTop + ((i - 1) // cols) * (cell + gap) - st.iconOff
            if y + cell <= gridTop || y >= cx.h
                continue
            on := (n = curIc)
            hot := (i = st.hotCell)
            st.cellR.Push([i, x, y, cell, cell])
            bg := on ? Th.c.sel : (hot ? Th.c.field : Th.c.card)
            this.FillRR(gr, x, y, cell, cell, 12 * s, bg)
            if on
                this.StrokeRR(gr, x + 0.75, y + 0.75, cell - 1.5, cell - 1.5, 12 * s, Th.c.acc, 1.5)
            else
                this.StrokeRR(gr, x + 0.5, y + 0.5, cell - 1, cell - 1, 12 * s, hot ? Th.c.line2 : Th.c.line, 1)
            isz := 22 * s
            this.Icon(gr, n, x + (cell - isz) / 2, y + (cell - isz) / 2, isz, on ? Th.c.accL : (hot ? Th.c.hi : Th.c.dim), bg, 1.8)
        }
        i := st.names.Length + 1
        x := gx + Mod(i - 1, cols) * (cell + gap)
        y := gridTop + ((i - 1) // cols) * (cell + gap) - st.iconOff
        st.addR := (y + cell > gridTop && y < cx.h) ? [x, y, cell, cell] : 0
        if st.addR {
            hot := (st.hotCell = -1)
            bg := hot ? Th.c.accL : Th.c.acc
            this.FillRR(gr, x, y, cell, cell, 12 * s, bg)
            this.Icon(gr, "plus", x + (cell - 22 * s) / 2, y + (cell - 22 * s) / 2, 22 * s, 0xFFFFFFFF, bg)
        }
        this.ClipOff(gr)
        if st.iconMax > 0 {
            this.FillRR(gr, cx.w - 4 * s, gridTop, 3 * s, gridH, 1.5 * s, Th.c.field)
            thumb := Max(28 * s, gridH * gridH / gridTotal)
            this.FillRR(gr, cx.w - 4 * s, gridTop + (gridH - thumb) * st.iconOff / st.iconMax, 3 * s, thumb, 1.5 * s, Th.c.line2)
        }
    }

    static PickListBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawPickList(cx, st), Th.c.bg)

    static DrawPickList(cx, st) {
        s := cx.s
        gr := cx.gr
        rh := st.rowH * s
        gap := 4 * s
        n := st.items.Length
        total := n * (rh + gap) - (n ? gap : 0)
        st.maxOff := Max(0, total - cx.h)
        off := Min(Max(st.off, 0), st.maxOff)
        st.off := off
        st.rects := []
        st.edits := []
        st.dels := []
        aw := cx.w - (total > cx.h ? 12 * s : 0)
        fnt := this.F(cx, 13)
        fnb := this.F(cx, 13, true)
        fs := this.F(cx, 11)
        for i, it in st.items {
            y := (i - 1) * (rh + gap) - off
            st.rects.Push([0, y, aw, rh])
            st.edits.Push(0)
            st.dels.Push(0)
            if y + rh < 0 || y > cx.h
                continue
            on := (i = st.sel)
            hot := (i = st.hot)
            bg := on ? Th.c.sel : (hot ? Th.c.field : Th.c.card)
            this.FillRR(gr, 0, y, aw, rh, 12 * s, bg)
            if on
                this.StrokeRR(gr, 0.75, y + 0.75, aw - 1.5, rh - 1.5, 12 * s, Th.c.acc, 1.5)
            else
                this.StrokeRR(gr, 0.5, y + 0.5, aw - 1, rh - 1, 12 * s, hot ? Th.c.line2 : Th.c.line, 1)
            right := 14 * s
            if st.acts {
                dr := [aw - 14 * s - 24 * s, y + (rh - 24 * s) / 2, 24 * s, 24 * s]
                er := [dr[1] - 28 * s, dr[2], 24 * s, 24 * s]
                st.dels[i] := dr
                st.edits[i] := er
                this.Icon(gr, "trash", dr[1] + 3 * s, dr[2] + 3 * s, 18 * s, (hot && st.hotKind = "del") ? 0xFFF87171 : Th.c.dim2, bg, 1.6)
                this.Icon(gr, "pencil", er[1] + 3 * s, er[2] + 3 * s, 18 * s, (hot && st.hotKind = "edit") ? Th.c.accL : Th.c.dim2, bg, 1.6)
                right := aw - er[1] + 8 * s
            } else if it.mark {
                this.Icon(gr, "check", aw - 32 * s, y + (rh - 18 * s) / 2, 18 * s, Th.c.accL, bg, 2)
                right := 44 * s
            }
            if it.chip != "" {
                cw := this.TextSize(gr, fs, it.chip)[1] + 22 * s
                chh := 26 * s
                cxp := aw - right - cw
                cyp := y + (rh - chh) / 2
                this.FillRR(gr, cxp, cyp, cw, chh, chh / 2, Th.c.field)
                this.StrokeRR(gr, cxp + 0.5, cyp + 0.5, cw - 1, chh - 1, chh / 2, Th.c.line2, 1)
                this.TextIn(gr, fs, it.chip, cxp, cyp, cw, chh, Th.c.txt2)
                right += cw + 10 * s
            }
            if it.sub != "" {
                this.TextRY(gr, fs, it.sub, aw - right, y, rh, Th.c.dim2)
                right += this.TextSize(gr, fs, it.sub)[1] + 12 * s
            }
            maxw := aw - 16 * s - right - 6 * s
            if it.sub2 != "" {
                this.TextAtY(gr, fnb, this.Fit(gr, fnb, it.name, maxw), 16 * s, y + 4 * s, rh * 0.5, on ? Th.c.hi : Th.c.accL)
                this.TextAtY(gr, fs, this.Fit(gr, fs, it.sub2, maxw), 16 * s, y + rh * 0.47, rh * 0.45, Th.c.dim)
            } else if it.fam {
                fm := this.OpenFamily(it.name)
                if fm {
                    f := this.Font(16 * s, 0, fm)
                    this.TextAtY(gr, f, this.Fit(gr, f, it.name, maxw), 16 * s, y, rh, on ? Th.c.hi : Th.c.txt2)
                    DllCall("gdiplus\GdipDeleteFont", "Ptr", f)
                    DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", fm)
                } else
                    this.TextAtY(gr, fnt, this.Fit(gr, fnt, it.name, maxw), 16 * s, y, rh, Th.c.dim)
            } else
                this.TextAtY(gr, fnt, this.Fit(gr, fnt, it.name, maxw), 16 * s, y, rh, on ? Th.c.hi : Th.c.txt2)
        }
        if n = 0 && st.empty != ""
            this.TextAtY(gr, fnt, st.empty, 6 * s, 0, 44 * s, Th.c.dim2)
        if total > cx.h {
            vh := cx.h - 4 * s
            thh := Max(28 * s, vh * cx.h / total)
            ty := 2 * s + (vh - thh) * off / (total - cx.h)
            this.FillRR(gr, cx.w - 6 * s, ty, 4 * s, thh, 2 * s, Th.c.line2)
        }
    }

    static FontPreviewBitmap(w, h, st) => this.Render(w, h, (cx) => Gfx.DrawFontPreview(cx, st), Th.c.bg)

    static DrawFontPreview(cx, st) {
        s := cx.s
        gr := cx.gr
        this.CardBase(cx)
        this.TextXY(gr, this.F(cx, 10, true), "Предпросмотр", 18 * s, 14 * s, Th.c.dim2)
        fm := this.OpenFamily(st.name)
        if !fm {
            this.TextXY(gr, this.F(cx, 13), "Шрифт не найден", 18 * s, 44 * s, Th.c.dim)
            return
        }
        pad := 18 * s
        mw := cx.w - 2 * pad
        y := 38 * s
        for ln in [[st.name, 20, 0, Th.c.accL], ["Aa Бб Яя 0123", 34, 0, Th.c.hi]
            , ["Приветствую, иду, ожидайте.", 17, 0, Th.c.txt2], ["Приветствую, иду, ожидайте.", 17, 1, Th.c.txt2]
            , ["abcdefghijklmnopqrstuvwxyz", 12, 0, Th.c.dim]
            , ["абвгдеёжзийклмнопрстуфхцчшщъыьэюя", 12, 0, Th.c.dim]
            , ["0123456789 .,:;!?/%()+-=", 12, 0, Th.c.dim]] {
            f := this.Font(ln[2] * s, ln[3], fm)
            txt := this.Fit(gr, f, ln[1], mw)
            this.TextXY(gr, f, txt, pad, y, ln[4])
            y += this.TextSize(gr, f, "Ag")[2] + 5 * s
            DllCall("gdiplus\GdipDeleteFont", "Ptr", f)
        }
        DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", fm)
    }


}
class Motion {
    static opts := Map("Enabled", 1, "Speed", 2)
    static enabled => this.opts["Enabled"] = 1
    static jobs := Map(), timer := () => Motion.Tick()

    static Load() {
        this.opts["Enabled"] := ReadInt("Motion", "Enabled", 1) = 2 ? 2 : 1
        this.opts["Speed"] := Max(1, Min(3, ReadInt("Motion", "Speed", 2)))
    }

    static Save(k, c, *) {
        v := UI.SegGet(c)
        if !SaveOption(v, "Motion", k) {
            UI.SegSet(c, this.opts[k])
            return
        }
        this.opts[k] := v
        if k = "Enabled" && !this.enabled {
            keys := []
            for h in this.jobs
                keys.Push(h)
            for h in keys {
                if this.jobs.Has(h) {
                    this.jobs[h].draw.Call(1)
                    this.Stop(h)
                }
            }
        }
    }

    static Duration(k, ms) {
        if !this.enabled
            return 0
        speed := this.opts["Speed"]
        return Round(ms * [0.65, 1, 1.5][speed])
    }

    static SectionHover(c, w, h, st, paint) {
        ; One redraw per grid, with an independent start time for each icon.
        hwnd := c.Hwnd
        job := this.jobs.Get(hwnd, 0)
        active := job && job.HasOwnProp("starts")
        if !active && !st.hot
            return false
        if !active {
            this.Stop(hwnd, true)
            job := {starts: Map(), ms: this.Duration("Sections", 420), done: 0, progress: 0}
        }
        now := A_TickCount
        starts := job.starts
        ms := job.ms
        if st.hot && (!starts.Has(st.hot) || now - starts[st.hot] >= ms)
            starts[st.hot] := job.start := now
        job.draw := (p) => Motion.SectionFrame(c, w, h, st, paint, starts, ms, p >= 1)
        job.draw.Call(0)
        if !active
            this.Register(hwnd, job)
        return true
    }

    static SectionFrame(c, w, h, st, paint, starts, ms, finished) {
        st.phases.Clear()
        if !finished {
            now := A_TickCount
            for i, start in starts {
                if now - start < ms {
                    t := (now - start) / ms
                    st.phases[i] := t*t*(3-2*t)
                }
            }
        }
        Gfx.SetImage(c, Gfx.Render(w, h, paint, Th.c.bg, true))
    }

    static Run(h, ms, draw, done := 0) {
        this.Stop(h, true)
        if !ms {
            draw.Call(1)
            if done
                done.Call(false)
            return
        }
        this.Register(h, {start: A_TickCount, ms: ms, draw: draw, done: done, progress: 0})
    }

    static Register(h, job) {
        wasEmpty := !this.jobs.Count
        this.jobs[h] := job
        if wasEmpty
            SetTimer(this.timer, 15)
    }

    static Stop(h, replace := false) {
        if this.jobs.Has(h) {
            job := this.jobs.Delete(h)
            if job.done
                job.done.Call(replace)
            if !this.jobs.Count
                SetTimer(this.timer, 0)
        }
    }

    static Tick() {
        Critical()
        keys := []
        for h in this.jobs
            keys.Push(h)
        for h in keys {
            if !this.jobs.Has(h)
                continue
            j := this.jobs[h]
            t := Min(1, (A_TickCount - j.start) / j.ms)
            j.progress := t*t*(3-2*t)
            try j.draw.Call(j.progress)
            catch
                t := 1
            if t >= 1 && this.jobs.Get(h, 0) = j
                this.Stop(h)
        }
    }

    static Bitmap(c, target, kind := "Buttons", ms := 100) {
        h := c.Hwnd
        this.Stop(h, true)
        dur := this.Duration(kind, ms)
        if dur && target && DllCall("IsWindowVisible", "Ptr", h) {
            src := DllCall("SendMessageW", "Ptr", h, "UInt", 0x173, "Ptr", 0, "Ptr", 0, "Ptr")
            old := src ? this.Copy(src) : 0
            if old {
                ControlGetPos(, , &w, &height, h)
                this.Run(h, dur, p => Motion.Blend(c, old, target, w, height, p),
                    replace => (DllCall("DeleteObject", "Ptr", old), replace ? DllCall("DeleteObject", "Ptr", target) : Gfx.SetImage(c, target)))
                return
            }
        }
        Gfx.SetImage(c, target)
    }

    static Copy(b) => DllCall("CopyImage", "Ptr", b, "UInt", 0, "Int", 0, "Int", 0, "UInt", 0x2000, "Ptr")

    static Blend(c, old, target, w, h, p) {
        if p >= 1
            return
        b := this.Copy(old)
        if !b
            return
        dst := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
        src := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
        a := DllCall("SelectObject", "Ptr", dst, "Ptr", b, "Ptr")
        z := DllCall("SelectObject", "Ptr", src, "Ptr", target, "Ptr")
        ok := DllCall("gdi32\GdiAlphaBlend", "Ptr", dst, "Int", 0, "Int", 0, "Int", w, "Int", h,
            "Ptr", src, "Int", 0, "Int", 0, "Int", w, "Int", h, "UInt", Round(255*p) << 16)
        DllCall("SelectObject", "Ptr", dst, "Ptr", a)
        DllCall("SelectObject", "Ptr", src, "Ptr", z)
        DllCall("DeleteDC", "Ptr", dst)
        DllCall("DeleteDC", "Ptr", src)
        if ok
            Gfx.SetImage(c, b)
        else
            DllCall("DeleteObject", "Ptr", b)
    }

    static Open(g, alpha := 255) {
        if !this.Duration("Windows", 110)
            return
        g.Opt("+E0x80000")
        UI.Alpha(g, 0)
        this.Run(g.Hwnd, this.Duration("Windows", 110), p => UI.Alpha(g, Round(alpha*p)))
    }

    static Close(g, alpha := 255) {
        h := g.Hwnd
        start := this.jobs.Has(h) ? Round(alpha*this.jobs[h].progress) : alpha
        if !start || !DllCall("IsWindowVisible", "Ptr", h) || !this.Duration("Windows", 85) {
            this.Stop(h)
            this.Destroy(g)
            return
        }
        g.Opt("+Disabled +E0x80020")
        this.Run(h, this.Duration("Windows", 85), p => UI.Alpha(g, Round(start*(1-p))), (*) => Motion.Destroy(g))
    }

    static Destroy(g) {
        UI.Forget(g)
        g.Destroy()
    }
}

class Hover {
    static items := Map(), users := Map(), cur := 0
    static pending := false, refresh := () => Hover.Tick()

    static Add(c, fn, motion := false) {
        this.items[c.Hwnd] := {owner: c.Gui.Hwnd, fn: fn, motion: motion}
    }

    static Group(c, hit, draw) {
        this.items[c.Hwnd] := {owner: c.Gui.Hwnd, hit: hit, draw: draw, index: 0, motion: true}
    }

    static Index(c) => this.items[c.Hwnd].index

    static ChipAt(c, rects) {
        x := UI.CursorIn(c)[1]
        for i, rect in rects
            if x >= rect[1] && x < rect[1] + rect[2]
                return i
        return 0
    }

    static Paint(it, hot) {
if it.HasProp("hit") {
index := hot ? it.hit.Call() : 0
if index != it.index {
it.index := index
it.draw.Call()
}
} else
it.fn.Call(hot)
    }

    static RemoveGui(g) {
        ; Detach callbacks by owner without releasing controls during GUI enumeration.
        previous := A_IsCritical
        Critical()
        try {
            owner := g.Hwnd
            keep := Map()
            for hwnd, entry in this.items {
                if entry.owner != owner
                    keep[hwnd] := entry
                else if this.cur = hwnd
                    this.cur := 0
            }
            this.items := keep
        } finally Critical(previous)
    }

    static Start(g) {
        this.users[g.Hwnd] := true
        this.Queue()
    }

    static Stop(g) {
        if this.users.Has(g.Hwnd)
            this.users.Delete(g.Hwnd)
        if this.items.Has(this.cur) && this.items[this.cur].owner = g.Hwnd
            this.Leave()
        this.Queue()
    }

    static Leave() {
        old := this.cur
        this.cur := 0
        if this.items.Has(old)
            try this.Paint(this.items[old], false)
    }

    ; Coalesce mouse messages without delaying refresh during continuous movement.
    static Queue(w := 0, l := 0, msg := 0, hwnd := 0) {
        if msg = 0x2A3 && hwnd = this.cur
            this.Leave()
        if this.users.Count && !this.pending {
            this.pending := true
            SetTimer(this.refresh, -16)
        }
    }

    static Tick() {
        this.pending := false
        if !this.users.Count
            return
        MouseGetPos(, , , &ctl, 2)
        this.Update(ctl)
    }

    static Update(ctl) {
        if this.cur && ctl != this.cur
            this.Leave()
        if !this.items.Has(ctl)
            return
        it := this.items[ctl]
        if !this.users.Has(it.owner)
            return
        if !this.cur {
            ; TME_LEAVE requests WM_MOUSELEAVE even when the pointer leaves the app.
            track := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
            NumPut("UInt", track.Size, "UInt", 2, "Ptr", ctl, track)
            DllCall("TrackMouseEvent", "Ptr", track)
            this.cur := ctl
        } else if !it.motion
            return
        try this.Paint(it, true)
    }
}

HsCatIcon(cat) {
    static m := Map("Избранное", "star", "Телепорты", "pin", "Наказания", "shield", "Команды", "term"
        , "Ответы игрокам", "msg", "Дискорд", "headset"
        , "Репорты", "ev", "Мероприятия", "ev"
        , "Справка по игре", "book", "Боевой пропуск и обновления", "ticket"
        , "Предметы и транспорт", "car", "Работы и локации", "briefcase"
        , "Навыки персонажа", "skill")
    return m.Get(cat, "cheat")
}

HsCatColor(cat) {
    static m := Map("Избранное", 0xFFFACC15, "Телепорты", 0xFF6EA0FF, "Наказания", 0xFFF87171, "Команды", 0xFFA78BFA
        , "Ответы игрокам", 0xFF34D399, "Дискорд", 0xFF818CF8
        , "Репорты", 0xFFFBBF24, "Мероприятия", 0xFFFF8A4B
        , "Справка по игре", 0xFFFB923C, "Боевой пропуск и обновления", 0xFFE879F9
        , "Предметы и транспорт", 0xFF38BDF8, "Работы и локации", 0xFF84CC16
        , "Навыки персонажа", 0xFFC084FC)
    return m.Get(cat, 0xFF8A8A8A)
}

Toast(text, ms := 1800, border := Th.accentBorder, macroName := "") {
    static cur := 0
    Critical("On")
    if cur {
        try Motion.Stop(cur.Hwnd)
        try cur.Destroy()
    }
    t := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000")
    cur := t
    try {
        t.BackColor := UI.HEAD
        t.MarginX := 20, t.MarginY := 12
        if macroName != "" {
            UI.Font_(t, "s12 bold")
            prefix := t.Add("Text", "", "Макрос")
            prefix.GetPos(, , &prefixWidth)
            UI.Font_(t, "s12 bold", Th.s.acc)
            t.Add("Text", "x+5 yp w" (435 - prefixWidth) " +0x4000 +0x80", "«" macroName "»")
        }
        UI.Font_(t, "s12 norm")
        t.Add("Text", macroName != "" ? "xm y+4 w440" : "", text)
        UI.Alpha(t, 0)
        t.Show("NoActivate x-9999 y-9999")
        t.GetPos(, , &w, &h)
        t.Move((A_ScreenWidth - Gfx.Px(w)) // 2, 40)
        UI.Frame(t, border)
        UI.Alpha(t, 238)
        Motion.Open(t, 238)
    } catch {
        try t.Destroy()
        Critical("Off")
        return 0
    }
    Critical("Off")
    if ms > 0
        SetTimer(() => Toast_Kill(t), -ms)
    return t
}

Toast_Kill(t) {
    try Motion.Close(t, 238)
}

TriggerActive(*) => GameActive() || (Cfg.AllWindows && !WinActive("ahk_pid " DllCall("GetCurrentProcessId")))
GameActive(*) => WinActive("ahk_exe GTA5.exe")

; Exit stops this action, including any outer loop of commands.
RequireGame() {
    if !GameActive()
        Exit()
}

GameSend(keys) {
    RequireGame()
    Send(keys)
}

GameInput(keys, target := 0) {
    if !target
        RequireGame()
    else if !TriggerActive() || !WinActive("ahk_id " target)
        Exit()
    SendInput(keys)
}

GameText(text, after := "", target := 0) {
    if RegExMatch(text, "^/[a-zA-Z0-9_]+ $") {
        GameInput("{Text}" SubStr(text, 1, -1), target)
        GameInput("{Space}", target)
    } else
        GameInput("{Text}" text, target)
    if after != ""
        GameInput(after, target)
}

ChatCmd(cmd, pre := 400, post := 400) {
    GameSend("{sc014}")
    Sleep(pre)
    GameText(cmd, "{Enter}")
    Sleep(post)
}


ChatRaw(cmd) => ChatCmd(cmd, 300, 300)

InList(arr, v) {
    for item in arr {
        if item = v
            return true
    }
    return false
}

class Counter {
    static Add(n) {
        previous := A_IsCritical
        Critical()
        try {
            Cfg.RollDay()
            wd := Cfg.WD(Cfg.CurDate)
            oldDay := Cfg.Day, oldWeek := Cfg.Week
            Cfg.Day := Cfg.Days[wd] := Max(0, oldDay + n)
            Cfg.Week := Max(0, oldWeek + Cfg.Day - oldDay)
            if !Cfg.SaveCounter() {
                Cfg.Day := Cfg.Days[wd] := oldDay
                Cfg.Week := oldWeek
                return false
            }
        } finally Critical(previous)
        Overlay.Update()
        return true
    }
}

class Overlay {
    static g := 0, tDay := 0, tWeek := 0, tDot := 0, shown := true, moving := false

    static OpacityAlpha() => Round(255 * Cfg.OverlayOpacity / 100)

    static Create(alpha := "") {
        g := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000")
        g.BackColor := UI.BG
        g.MarginX := 0, g.MarginY := 0
        UI.Font_(g, "s11 bold", Th.s.hi)
        this.tDay := g.Add("Text", "x0 y0 w104 h30 Center +0x200 +0x100 Background" UI.BG, "")
        UI.Font_(g, "s11 bold", UI.ACC)
        this.tWeek := g.Add("Text", "x104 y0 w108 h30 Center +0x200 +0x100 Background" UI.HEAD, "")
        g.SetFont("s13 norm c6B7280", "Segoe UI Symbol")
        this.tDot := g.Add("Text", "x212 y0 w32 h30 Center +0x200 +0x100 Background" UI.BG, "●")
        for c in [this.tDay, this.tWeek, this.tDot]
            UI.Drag(c, g)
        this.g := g
        this.shown := !Cfg.OverlayHidden
        this.Update()
        UI.Alpha(g, alpha = "" ? this.OpacityAlpha() : alpha)
        UI.Frame(g, 0x404040)
        g.Show("NoActivate x" Cfg.X " y" Cfg.Y " w244 h30" (this.shown ? "" : " Hide"))
    }

    static RecolorPrep() {
        if !this.g
            return 0
        if this.moving
            this.EndMove(this.g.Hwnd)
        old := this.g
        this.g := 0
        this.Create(0)
        ng := this.g
        this.UpdateIndicator()
        if !this.shown
            ng.Hide()
        return {old: old, ng: ng, vis: this.shown}
    }

    static RecolorDone(o) {
        if !o
            return
        UI.Alpha(o.ng, this.OpacityAlpha())
        UI.Forget(o.old)
        try o.old.Destroy()
    }

    static Update() {
        if !this.g
            return
        this.tDay.Text := "День: " Cfg.Day
        this.tWeek.Text := "Неделя: " Cfg.Week
        try Settings.MainRefresh()
    }

    static UpdateIndicator() {
        if !this.tDot
            return
        try {
            this.tDot.SetFont("c" (ReportClicker.on ? "41C98A" : Cfg.ClickerEnabled ? "D9828B" : "6B7280"))
            this.tDot.Redraw()
        }
    }

    static Move() {
        if this.g
            this.g.Move(Cfg.X, Cfg.Y)
    }

    static BeginMove() {
        if !this.g
            return
        if this.moving {
            this.EndMove(this.g.Hwnd)
            return
        }
        if !this.shown {
            Toast("Сначала покажите счётчик")
            return
        }
        this.moving := true
        this.g.Opt("-E0x20")
        try UI.BtnSet(Settings.overlayMoveBtn, "Готово")
        Toast("Перетащите счётчик мышью")
    }

    static EndMove(hwnd) {
        if !this.moving || !this.g || hwnd != this.g.Hwnd
            return
        this.g.GetPos(&x, &y)
        this.g.Opt("+E0x20")
        this.moving := false
        Cfg.X := x, Cfg.Y := y
        SaveSettings(path => (IniWrite(x, path, "Coords", "X"), IniWrite(y, path, "Coords", "Y")), "положение счётчика")
        try UI.BtnSet(Settings.overlayMoveBtn, "Переместить")
    }

    static Toggle() {
        if !this.g
            return
        if this.moving
            this.EndMove(this.g.Hwnd)
        if this.shown
            this.g.Hide()
        else
            this.g.Show("NoActivate")
        this.shown := !this.shown
        Cfg.OverlayHidden := !this.shown
        SaveOption(Cfg.OverlayHidden, "Overlay", "Hidden", "видимость счётчика")
        try UI.BtnSet(Settings.overlayVisibilityBtn, this.shown ? "Скрыть" : "Показать", "", this.shown ? "g" : "p")
    }

    static AdjustOpacity(step) {
        Cfg.OverlayOpacity := Min(100, Max(35, Cfg.OverlayOpacity + step))
        if this.g
            UI.Alpha(this.g, this.OpacityAlpha())
        try Settings.overlayOpacityText.Text := Cfg.OverlayOpacity "%"
        SaveOption(Cfg.OverlayOpacity, "Overlay", "Opacity", "прозрачность счётчика")
    }
}

class ChatInput {
    static busy := false

    static Take() {
        previous := A_IsCritical
        Critical()
        try {
            if !this.busy {
                guard := ChatInput()
                this.busy := true
                return guard
            }
        } finally Critical(previous)
        Toast("Дождитесь завершения текущей отправки в чат")
        return false
    }

    ; Exit() при потере фокуса тоже освобождает локальные переменные.
    __Delete() {
        ChatInput.busy := false
    }
}

Act_Vhod() {
    RequireGame()
    guard := ChatInput.Take()
    if !guard
        return
    for d in Cfg.LoginDefs {
        id := d[2]
        if !Cfg.Login[id] || Cfg.LoginHide.Has(id)
            continue
        cmd := d[1]
        if id = "templeader"
            cmd .= " " Cfg.Fraction
        else if id = "settime"
            cmd .= " " Cfg.SetTime
        ChatRaw(cmd)
    }
    for c in Cfg.LoginCustom {
        if c.on && !c.hide
            ChatRaw(c.cmd)
    }
}

Act_RepPlus() => Counter.Add(1)
Act_RepMinus() => Counter.Add(-1)

Act_FamStart() => FamilyCommand("/startfamtimer " Cfg.Fam " " Cfg.Radius " 120")
Act_FamList() => FamilyCommand("/listfamtimers", "{Enter}")
Act_FamStop() => FamilyCommand("/stopfamtimer", "{Space}")
Act_FamContinue() => FamilyCommand("/continuefamtimer", "{Space}")
Act_FamDelete() => FamilyCommand("/deletefamtimer", "{Space}")
Act_FEventOn() => FamilyCommand("/feventon " Cfg.Fam, "{Space}", true)
Act_FEventOff() => FamilyCommand("/feventoff " Cfg.Fam, "", true)

FamilyCommand(cmd, after := "", block := false) {
    guard := ChatInput.Take()
    if !guard
        return
    Sleep(150)
    if block {
        RequireGame()
        BlockInput("SendAndMouse")
    }
    GameSend("{sc014}")
    Sleep(150)
    GameText(cmd, after)
}

Act_CtpVeh(coords) {
    guard := ChatInput.Take()
    if !guard
        return
    for coord in coords {
        ChatCmd("/ctp " coord)
        ChatCmd("/veh taycan")
        GameSend("{sc026}")
        Sleep(400)
    }
}

Act_Strel() {
    Act_CtpVeh(["1322.335 3166 40", "1323.645 3161.631 40", "1324.868 3156.753 40", "1326.279 3152.227 40"
        , "1327.381 3147.303 40", "1328.679 3142.537 40", "1330.351 3137.679 40", "1331.435 3132.999 40"
        , "1205.05 3132.86 40", "1206.50 3128.19 40", "1207.57 3123.31 40", "1208.80 3118.48 40"
        , "1209.97 3113.53 40", "1211.49 3108.63 40", "1212.92 3103.74 40", "1214.29 3098.85 40"])
}

Act_AR() {
    Act_CtpVeh(["335.964 34.881 90.306", "337.785 39.772 91.424", "339.524 45.718 92.720", "340.392 50.803 93.803"
        , "342.119 56.149 94.946", "951.294 -1791.919 32.457", "950.615 -1800.514 32", "949.94 -1807.28 32"
        , "949.23 -1814.99 32", "948.66 -1821.97 32", "-44.93 -1806.61 28", "-50.78 -1801.93 28"
        , "-56.64 -1797.23 28", "-60.93 -1793.80 28", "-66.42 -1789.45 28", "669.27 655.70 130"
        , "675.14 652.96 130", "682.27 649.95 130", "688.71 647.18 130", "694.22 644.80 130"
        , "1302.87 1179.16 108", "1302.88 1172.43 108", "1302.92 1167.30 108", "1302.89 1161.93 108"
        , "1302.92 1154.16 108", "957.28 -143.48 76", "962.19 -146.61 76", "967.20 -149.79 76"
        , "972.12 -152.91 76", "977.03 -156.48 76", "976.30 -2470.87 30", "971.06 -2470.27 30"
        , "965.27 -2469.61 30", "959.57 -2468.96 30", "953.97 -2468.37 30"])
}

TurnCamera(angle) {
    dx := Round(angle * 6)
    step := (dx > 0) ? 20 : -20
    while Abs(dx) > Abs(step) {
        RequireGame()
        DllCall("mouse_event", "UInt", 0x0001, "Int", step, "Int", 0, "UInt", 0, "UPtr", 0)
        dx -= step
        Sleep(15)
    }
    RequireGame()
    if dx != 0
        DllCall("mouse_event", "UInt", 0x0001, "Int", dx, "Int", 0, "UInt", 0, "UPtr", 0)
}

Act_Derb() {
    guard := ChatInput.Take()
    if !guard
        return
    coords := ["3040 -4568.21 15", "3037.23 -4568.73 15", "3034.12 -4570.03 15", "3029.83 -4570.98 15"
        , "3025.13 -4572.49 15", "3021.66 -4573.54 15", "3018.42 -4574.73 15", "3014.77 -4575.69 15"
        , "3087.505 -4811.254 15", "3093.481 -4808.721 15", "3101.296 -4805.409 15", "3106.813 -4803.071 15"
        , "3088.01 -4717.32 14.61", "3095.18 -4720.91 14.61", "3101.45 -4720.23 14.61", "3089.13 -4685.09 15.41"]
    phantom := ["3087.505 -4811.254 15", "3093.481 -4808.721 15", "3101.296 -4805.409 15", "3106.813 -4803.071 15"]
    tanker := ["3088.01 -4717.32 14.61", "3095.18 -4720.91 14.61", "3101.45 -4720.23 14.61", "3089.13 -4685.09 15.41"]
    for coord in coords {
        c := Trim(coord)
        ChatCmd("/ctp " c)
        GameSend("{sc014}")
        Sleep(1000)
        if InList(phantom, c) {
            GameText("/veh phantom2 67 67", "{Enter}")
            Sleep(200)
        } else if InList(tanker, c) {
            GameText("/veh tankercar", "{Enter}")
            Sleep(200)
        } else {
            GameText("/rveh matiz 135 135 4 4", "{Enter}")
        }
        if c = "3087.505 -4811.254 15" {
            Sleep(300)
            TurnCamera(-790)
            SoundPlay("*64")
        }
        if c = "3088.01 -4717.32 14.61" {
            Sleep(300)
            TurnCamera(400)
            SoundPlay("*64")
        }
        Sleep(400)
    }
    ChatCmd("/ctp 3032.748 -4703.704 15")
    GameSend("{sc014}")
    Sleep(400)
    GameSend("{sc014}")
    SendVbCommands()
}

Act_Vb() {
    guard := ChatInput.Take()
    if guard
        SendVbCommands()
}

SendVbCommands() {
    for coord in ["-268 -736 125", "-266.730 -731.052 125", "-293.955 -728.136 123"] {
        ChatCmd("/ctp " coord, 400, 500)
        GameSend("{sc014}")
        Sleep(400)
        if coord != "-293.955 -728.136 123"
            GameText("/veh bdivo 135 135", "{Enter}")
        else
            GameText("/eventon", "{Enter}")
        Sleep(400)
    }
}

Act_SpecOff() {
    guard := ChatInput.Take()
    if !guard
        return
    RequireGame()
    BlockInput("SendAndMouse")
    GameSend("{sc14}")
    Sleep(150)
    GameText("/specoff", "{Enter}")
    Sleep(300)
    GameSend("{F5}")
}

Act_Issue() {
    Issue.Toggle()
}

class Issue {
    static running := false, sending := false, stopRequested := false
    static hwnd := 0
    static commands := [], done := 0, lastLine := 0, lastCommand := "", delay := 0
    static timer := 0, hideTimer := 0, g := 0, title := 0, count := 0, bar := 0, last := 0

    static Toggle() {
        if this.running {
            this.stopRequested := true
            if !this.sending
                this.Finish(true)
            else
                this.title.Text := "Остановка после текущей строки…"
            return
        }
        if !GameActive()
            return
        guard := ChatInput.Take()
        if !guard
            return
        this.commands := []
        for line, command in Cfg.Commands {
            command := Trim(command)
            if command != ""
                this.commands.Push({line: line, text: command})
        }
        if !this.commands.Length {
            Toast("Нет сохранённых команд!")
            return
        }
        this.delay := Settings.ReadIssueDelay()
        if this.delay < 0
            return
        this.hwnd := GameActive()
        if !this.hwnd {
            Toast("Сначала активируйте окно GTA5")
            return
        }
        if !SaveOption(this.delay, "App", "IssueDelay", "задержку выдачи")
            return
        Cfg.IssueDelay := this.delay
        this.done := 0, this.lastLine := 0, this.lastCommand := ""
        this.stopRequested := false
        if !this.timer
            this.timer := () => Issue.Next()
        this.Show()
        this.Update()
        previous := A_IsCritical
        Critical()
        try {
            SetTimer(this.timer, -100)
            this.running := guard
        } finally Critical(previous)
    }

    static CheckActive() {
        if this.running && GameActive() = this.hwnd
            return true
        if this.running {
            this.stopRequested := true
            this.Finish(true)
        }
        return false
    }

    static Next() {
        if !this.CheckActive()
            return
        this.sending := true
        try {
            item := this.commands[this.done + 1]
            if !this.CheckActive()
                return
            Send("{sc014}")
            Sleep(250)
            if !this.CheckActive()
                return
            SendInput("{Text}" item.text)
            if !this.CheckActive()
                return
            SendInput("+{Enter}")
            Sleep(200)
            if !this.CheckActive()
                return
            Send("{Enter}")
            this.done++, this.lastLine := item.line, this.lastCommand := item.text
        } catch {
            this.Finish(true)
            Toast("Выдача остановлена: ошибка отправки")
            return
        } finally {
            this.sending := false
        }
        this.Update()
        if this.stopRequested || this.done = this.commands.Length
            this.Finish(this.stopRequested)
        else
            SetTimer(this.timer, -Max(1, this.delay))
    }

    static Finish(stopped) {
        SetTimer(this.timer, 0)
        this.running := false
        this.title.Text := stopped ? "Выдача остановлена" : "Выдача завершена"
        this.Update()
        if !this.hideTimer
            this.hideTimer := () => Issue.Hide()
        SetTimer(this.hideTimer, -15000)
    }

    static Show() {
        if !this.g {
            g := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000")
            g.BackColor := UI.HEAD
            g.MarginX := 0, g.MarginY := 0
            UI.Font_(g, "s11 bold", Th.s.hi)
            this.title := g.Add("Text", "x16 y10 w548 h25 +0x200 Background" UI.HEAD)
            UI.Font_(g, "s10 norm", Th.s.txt2)
            this.count := g.Add("Text", "x16 y36 w548 h22 +0x200 Background" UI.HEAD)
            this.bar := g.Add("Progress", "x16 y65 w548 h12 Range0-1000 c" UI.ACC " Background" UI.FIELD, 0)
            this.last := g.Add("Text", "x16 y86 w548 h24 +0x200 Background" UI.HEAD)
            this.g := g
            UI.Alpha(g, 238)
            UI.Frame(g)
        }
        if this.hideTimer
            SetTimer(this.hideTimer, 0)
        this.title.Text := "Выполняется выдача - повторное нажатие остановит ее"
        this.g.Show("NoActivate x" ((A_ScreenWidth - 580) // 2) " y16 w580 h118")
    }

    static Update() {
        total := this.commands.Length
        this.count.Text := "Выполнено: " this.done "    Осталось: " (total - this.done)
        this.bar.Value := Round(1000 * this.done / total)
        this.last.Text := this.lastLine
            ? "Последняя: строка: №" this.lastLine " " SubStr(this.lastCommand, 1, 48) (StrLen(this.lastCommand) > 48 ? "…" : "")
            : "Последняя: ещё нет выполненных строк"
    }

    static Hide() {
        if !this.running && this.g
            this.g.Hide()
    }
}

RunEvent(lines) {
    guard := ChatInput.Take()
    if !guard
        return
    SetKeyDelay(5, 5)
    for i, line in lines {
        GameText(line, i < lines.Length ? "+{Enter}" : "")
        if i < lines.Length
            Sleep(300)
    }
}

EventDefs() {
    static list := ""
    if list
        return list
    o := "/o Уважаемые игроки, сейчас будет проведено мероприятие под названием `"{}`", призовой фонд которого составляет 50.000$. Если вы хотите принять в нем участие, введите команду /event."
    list := [
        {trig: ".прятки", title: "Прятки", lines: ["/tp id", "/eventon"
            , "/gw id weapon_heavysniper_mk2 9999", "/gw id weapon_heavysniper_mk2 9999", "/gw id weapon_heavysniper_mk2 9999"
            , Format(o, "Прятки") "!", "/eventoff"]},
        {trig: ".дерби", title: "Дерби", lines: ["/tp id", "/eventon", "/veh matiz (30)", "/veh phantom2 (5)"
            , "/gw id weapon_rpg 9999", Format(o, "Дерби") "!", "/eventoff"]},
        {trig: ".вышибалы", title: "Вышибалы", lines: ["/tp id", "/eventon", "/veh bdivo 3"
            , "/gw id weapon_rpg 9999", Format(o, "Вышибалы") "!", "/eventoff"]},
        {trig: ".анекдоты", title: "Анекдоты", lines: ["/tp id", "/eventon"
            , "/gw id weapon_heavysniper_mk2 99999", "/gw id weapon_heavysniper_mk2 99999"
            , Format(o, "Конкурс анекдотов"), "/eventoff"]},
        {trig: ".экстрасенсы", title: "Экстрасенсы", lines: ["/tp id", "/eventon"
            , "/gw id weapon_firework 9999", "/gw id weapon_firework 9999"
            , "/veh vaz2109", "/veh tr3", "/veh speedo2", "/veh dominator6", "/veh ztype"
            , Format(o, "Битва Экстрасенсов"), "/eventoff"]}
    ]
    return list
}



ConvLayout(str) {
    static en := "qwertyuiop[]asdfghjkl;'zxcvbnm,./``QWERTYUIOP{}ASDFGHJKL:`"ZXCVBNM<>?~"
    static ru := "йцукенгшщзхъфывапролджэячсмитьбю.ёЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ,Ё"
    lat := 0, cyr := 0
    for ch in StrSplit(str) {
        if RegExMatch(ch, "[A-Za-z]")
            lat++
        else if RegExMatch(ch, "[А-Яа-яЁё]")
            cyr++
    }
    from := (cyr > lat) ? ru : en
    to := (cyr > lat) ? en : ru
    out := ""
    for ch in StrSplit(str) {
        p := InStr(from, ch, true)
        out .= p ? SubStr(to, p, 1) : ch
    }
    return out
}

Plural(n, a, b, c) {
    m := Mod(n, 100)
    if m >= 11 && m <= 14
        return c
    r := Mod(n, 10)
    if r = 1
        return a
    return (r >= 2 && r <= 4) ? b : c
}

TrgRank(it, terms) {
    best := 9
    tr := it.trig
    st := RegExReplace(tr, "^[^\p{L}\p{N}]+")
    for t in terms {
        if !StrCompare(tr, t, "Locale")
            r := 0
        else if !StrCompare(st, t, "Locale")
            r := 1
        else if InStr(tr, t, "Locale") = 1
            r := 2
        else if InStr(st, t, "Locale") = 1
            r := 3
        else if InStr(tr, t, "Locale")
            r := 4
        else if InStr(it.txt, t, "Locale")
            r := 5
        else if InStr(it.cat, t, "Locale")
            r := 6
        else
            r := 9
        if r < best
            best := r
    }
    return best
}

TrgRankSort(pool, terms) {
    if terms.Length = 0 || pool.Length < 2
        return pool
    keys := ""
    for i, it in pool
        keys .= Format("{:02d}{:03d}{:05d}", TrgRank(it, terms), Min(StrLen(it.trig), 999), i) "`n"
    keys := Sort(RTrim(keys, "`n"))
    out := []
    for k in StrSplit(keys, "`n")
        out.Push(pool[Integer(SubStr(k, 6))])
    return out
}

DecodeEscapes(s, code, replacement) {
    out := ""
    i := 1
    len := StrLen(s)
    while i <= len {
        ch := SubStr(s, i, 1)
        if ch = "\" && i < len {
            nx := SubStr(s, i + 1, 1)
            out .= (nx = code) ? replacement : (nx = "n") ? "`n" : nx
            i += 2
        } else {
            out .= ch
            i += 1
        }
    }
    return out
}

class TrgStore {
    static All := [], Mods := Map(), Customs := [], Deleted := Map(), Hidden := Map(), n := 0, hold := false, ready := false, active := Map()

    static readFailed := false
    static Path() => DATA_DIR "\triggers.txt"

    static Esc(s) {
        s := StrReplace(s, "\", "\\")
        s := StrReplace(s, "`t", "\t")
        s := StrReplace(s, "`r", "")
        return StrReplace(s, "`n", "\n")
    }

    static Unesc(s) => DecodeEscapes(s, "t", "`t")

    static Load() {
        this.Mods := Map()
        this.Customs := []
        this.Deleted := Map()
        this.readFailed := false
        if !FileExist(this.Path())
            return
        try {
            txt := FileRead(this.Path(), "UTF-8")
        } catch {
            this.readFailed := true
            return
        }
        for line in StrSplit(txt, "`n", "`r") {
            if line = ""
                continue
            p := StrSplit(line, "`t")
            if !this.ValidRecord(p) {
                this.readFailed := true
                continue
            }
            if p[1] = "C"
                this.Customs.Push({cat: this.Unesc(p[2]), trig: this.Unesc(p[3]), txt: this.Unesc(p[4]), female: p.Length >= 5 ? this.Unesc(p[5]) : "", sendNow: p.Length >= 6 ? (p[6] = "1") : -1, off: p.Length >= 7 && p[7] = "1"})
            else if p[1] = "D"
                this.Deleted[this.Unesc(p[2]) "|" this.Unesc(p[3])] := [this.Unesc(p[2]), this.Unesc(p[3])]
            else if p[1] = "M"
                this.Mods[this.Unesc(p[2]) "|" this.Unesc(p[3])] := {ocat: this.Unesc(p[2]), otrig: this.Unesc(p[3]), cat: this.Unesc(p[4]), trig: this.Unesc(p[5]), txt: this.Unesc(p[6]), off: (p[7] = "1"), female: p.Length >= 8 ? this.Unesc(p[8]) : "", sendNow: p.Length >= 9 && p[9] != "" ? (p[9] = "1") : -1}
        }
    }

    static ValidRecord(p) {
        if p.Length < 3 || Trim(p[2]) = "" || p[3] = "" || RegExMatch(this.Unesc(p[3]), "\s")
            return false
        switch p[1] {
        case "D":
            return p.Length = 3
        case "C":
            return p.Length >= 4 && p.Length <= 7 && Trim(this.Unesc(p[4]), " " Chr(9) Chr(10)) != ""
                && (p.Length < 6 || RegExMatch(p[6], "^[01]$"))
                && (p.Length < 7 || RegExMatch(p[7], "^[01]$"))
        case "M":
            ; Action overrides may have no text. Older records lack female/sendNow.
            return p.Length >= 7 && p.Length <= 9 && Trim(p[4]) != "" && p[5] != ""
                && !RegExMatch(this.Unesc(p[5]), "\s")
                && RegExMatch(p[7], "^[01]$") && (p.Length < 9 || RegExMatch(p[9], "^[01]?$"))
        }
        return false
    }

    static Save() {
        if this.readFailed {
            Toast("Запись триггеров заблокирована. Проверьте triggers.txt и перезапустите биндер", 4000)
            return false
        }
        if this.hold
            return true
        out := ""
        for it in this.All {
            if it.custom
                out .= Format("C`t{}`t{}`t{}`t{}`t{}`t{}`n", this.Esc(it.cat), this.Esc(it.trig), this.Esc(it.txt), this.Esc(it.female), it.sendNow ? "1" : "0", it.off ? "1" : "0")
            else if it.edited || it.off || it.female != "" || it.sendNow != it.o.sendNow {
                flag := it.off ? "1" : "0"
                out .= Format("M`t{}`t{}`t{}`t{}`t{}`t{}`t{}`t{}`n", this.Esc(it.o.cat), this.Esc(it.o.trig)
                    , this.Esc(it.cat), this.Esc(it.trig), this.Esc((it.fn && !it.live) ? "" : it.txt), flag, this.Esc(it.female), it.sendNow ? "1" : "0")
            }
        }
        ; Preserve overrides absent from the current release and permanent deletions.
        for key, m in this.Mods {
            if !this.Deleted.Has(key)
                out .= Format("M`t{}`t{}`t{}`t{}`t{}`t{}`t{}`t{}`n", this.Esc(m.ocat), this.Esc(m.otrig), this.Esc(m.cat), this.Esc(m.trig), this.Esc(m.txt), m.off ? "1" : "0", this.Esc(m.female), m.sendNow = -1 ? "" : (m.sendNow ? "1" : "0"))
        }
        for key, pair in this.Deleted
            out .= "D`t" this.Esc(pair[1]) "`t" this.Esc(pair[2]) "`n"
        try {
            if out = "" {
                if FileExist(this.Path())
                    FileDelete(this.Path())
                return true
            }
            DirCreate(DATA_DIR)
            WriteTextFile(this.Path(), out, "UTF-8-RAW")
            return true
        } catch as err {
            return SaveError("триггеры", err)
        }
    }

    static Sync() {
        if !this.ready || this.hold
            return
        wanted := Map(), used := Map()
        for it in this.All {
            if !it.off {
                wanted[it.trig] := it
                used[StrLower(it.trig)] := true
            }
        }
        for it in this.All {
            if it.off || it.alt = "" || used.Has(StrLower(it.alt))
                continue
            wanted[it.alt] := it
            used[StrLower(it.alt)] := true
        }

        ; Replies read the current text and gender when fired.
        next := Map()
        try {
            for trig, it in this.active {
                if wanted.Get(trig, 0) = it {
                    next[trig] := it
                    continue
                }
                HotIf(this.Context(it))
                try Hotstring(":?C1:" trig, , "Off")
            }
            for trig, it in wanted {
                if next.Has(trig)
                    continue
                HotIf(this.Context(it))
                try {
                    Hotstring(":?C1:" trig, it.fn && !it.live ? it.fn : this.SendReply.Bind(this, it), "On")
                    next[trig] := it
                }
            }
            this.active := next
        } finally HotIf()
    }

    static Context(it) {
        ; Disable expansion before AutoHotkey erases the abbreviation.
        static game := (*) => !ChatInput.busy && GameActive()
        static text := (*) => !ChatInput.busy && TriggerActive()
        return it.fn && !it.live ? game : text
    }

    static MissingContact(reply) {
        if !InStr(reply, "%chdis%") || Trim(Cfg.DisCH) != ""
            return false
        Toast("Укажите Дискорд ЧХ в настройках")
        return true
    }

    static SendReply(it, *) {
        reply := GenderReply(it)
        if this.MissingContact(reply)
            return
        guard := ChatInput.Take()
        if !guard
            return
        target := WinExist("A")
        if it.live
            it.fn.Call(reply, target)
        else
            this.SendParts(reply, target)
        if it.sendNow
            GameInput("{Enter}", target)
    }

    static SendParts(reply, target, macro := 0) {
        pos := 1
        while pos <= StrLen(reply) {
            found := RegExMatch(reply, "\{[^{}]+\}", &key, pos)
            special := found = pos
            part := special ? key[0] : found ? SubStr(reply, pos, found - pos) : SubStr(reply, pos)
            if macro {
                if !MyBinds.CheckFocus(macro)
                    return false
                SendInput(special ? part : "{Text}" part)
            } else if special
                GameInput(part, target)
            else
                GameText(part, "", target)
            pos += StrLen(part)
        }
        return true
    }

    static TakeEnter(&txt) {
        if !RegExMatch(txt, "i)\{enter\}$")
            return false
        txt := SubStr(txt, 1, -7)
        return true
    }

    static Kind(it) => it.custom ? "own" : (it.edited || it.off || it.female != "" || it.sendNow != it.o.sendNow) ? "mod" : "base"

    static Changed(it) => (it.cat !== it.o.cat) || (it.trig !== it.o.trig) || ((!it.fn || it.live) && it.txt !== it.o.txt) || it.sendNow != it.o.sendNow

    static Make(cat, trig, txt, fn, custom) {
        this.n += 1
        sendNow := this.TakeEnter(&txt)
        return {cat: cat, trig: trig, alt: ConvLayout(trig), txt: txt, female: "", fn: fn, custom: custom, edited: false, off: false, live: false
            , sendNow: sendNow, idx: 0, uid: this.n, o: {cat: cat, trig: trig, txt: txt, sendNow: sendNow}}
    }

    static AddBuilt(cat, trig, txt, fn := 0, live := false, sendNow := -1) {
        it := this.Make(cat, trig, txt, fn, false)
        if sendNow != -1
            it.sendNow := it.o.sendNow := sendNow
        it.live := live
        k := cat "|" trig
        if this.Deleted.Has(k) {
            this.Hidden[k] := it
            return it
        }
        if this.Mods.Has(k) {
            m := this.Mods[k]
            this.Mods.Delete(k)
            if m.trig != "" && (fn || m.txt != "") {
                it.cat := m.cat
                it.trig := m.trig
                it.alt := ConvLayout(it.trig)
                it.off := m.off
                if (!fn || live) && m.txt != ""
                    it.txt := m.txt
                loadedText := it.txt
                legacyEnter := this.TakeEnter(&loadedText)
                it.txt := loadedText
                it.sendNow := m.sendNow = -1 ? (legacyEnter || it.o.sendNow) : m.sendNow
                it.female := m.female
                it.edited := this.Changed(it)
            }
        }
        this.All.Push(it)
        if !it.off && this.IsVisible(it) {
            HS_LIST.Push(it)
            it.idx := HS_LIST.Length
        }
        return it
    }

    static NewCustom(cat, trig, txt, female := "", sendNow := -1, off := false) {
        it := this.Make(cat, trig, txt, 0, true)
        if sendNow != -1
            it.sendNow := sendNow
        it.female := female
        it.off := off
        this.All.Push(it)
        if !off && !this.hold && this.IsVisible(it) {
            HS_LIST.Push(it)
            it.idx := HS_LIST.Length
        }
        this.Sync()
        return it
    }

    static AddCustoms() {
        for r in this.Customs
            this.NewCustom(r.cat, r.trig, r.txt, r.female, r.sendNow, r.off)
        this.Customs := []
    }

    static Reindex() {
        if this.hold
            return
        HS_LIST.Length := 0
        for it in this.All {
            if it.off || !this.IsVisible(it) {
                it.idx := 0
                continue
            }
            HS_LIST.Push(it)
            it.idx := HS_LIST.Length
        }
        this.Sync()
    }

    ; Sync регистрирует и скрытые команды из All.
    static IsVisible(it) => it.custom || it.o.cat != "Транслиты"

    static VisibleItems() {
        items := []
        for it in this.All {
            if this.IsVisible(it)
                items.Push(it)
        }
        return items
    }

    static Cats() {
        out := []
        seen := Map()
        for it in this.VisibleItems() {
            if !seen.Has(it.cat) {
                seen[it.cat] := true
                out.Push(it.cat)
            }
        }
        if !seen.Has("Свои")
            out.Push("Свои")
        return out
    }

    static FieldError(cat, trig, txt, female, requireFemale := false, action := false) {
        if trig = ""
            return "Введите триггер"
        if StrLen(trig) > 40
            return "Триггер не длиннее 40 символов"
        if RegExMatch(trig, "\s")
            return "В триггере не должно быть пробелов"
        if cat = ""
            return "Выберите раздел"
        if StrLen(cat) > 40 || cat = "Избранное" || cat = "Транслиты" || cat = "*" || RegExMatch(cat, "[|\x00-\x1f]")
            return "Недопустимое название раздела"
        if !action && (Trim(RegExReplace(txt, "i)\{enter\}$"), " `t`r`n") = "" || (requireFemale && Trim(female, " `t`r`n") = ""))
            return "Введите текст"
        return ""
    }

    static Find(trig, exceptUid := 0) {
        lt := StrLower(trig)
        alt := StrLower(ConvLayout(trig))
        for it in this.All {
            if it.off || it.uid = exceptUid
                continue
            if StrLower(it.trig) = lt || StrLower(it.alt) = lt
                || (alt != "" && (StrLower(it.trig) = alt || StrLower(it.alt) = alt))
                return it
        }
        return 0
    }

    ; Keep existing item references alive so the editor can retry a failed write.
    static Change(items, action, saveFavs := false) {
        previous := A_IsCritical
        Critical("On")
        try {
            before := []
            for it in items
                before.Push([it, it.Clone()])
            allItems := this.All.Clone(), hidden := this.Hidden.Clone(), lastId := this.n
            deleted := this.Deleted.Clone(), mods := this.Mods.Clone(), favs := Cfg.Favs.Clone()
            this.links := []
            this.favsChanged := saveFavs
            committed := false
            this.hold := true
            try {
                result := action.Call()
                this.hold := false
                if !result || (this.favsChanged && !Cfg.SaveFavs())
                    return false
                if !this.Save() {
                    if this.favsChanged {
                        Cfg.Favs := favs
                        Cfg.SaveFavs()
                    }
                    return false
                }
                committed := true
            } finally {
                this.hold := false
                if !committed {
                    for pair in before {
                        for name, value in pair[2].OwnProps()
                            pair[1].%name% := value
                    }
                    this.All := allItems, this.Hidden := hidden, this.n := lastId
                    this.Deleted := deleted, this.Mods := mods, Cfg.Favs := favs
                    this.links := []
                }
            }
            this.Reindex()
            for link in this.links {
                if link[2] != ""
                    MyBinds.RenameTrigger(link[1], link[2])
                Cfg.RenameRecent(link[1], link[2])
            }
            this.links := []
            return result
        } finally {
            Critical(previous)
        }
    }

    static MoveFav(oldKey, it) {
        nk := it.cat "|" it.trig
        if oldKey == nk
            return
        this.links.Push([oldKey, nk])
        if Cfg.Favs.Has(oldKey) {
            Cfg.Favs.Delete(oldKey)
            Cfg.Favs[nk] := true
            this.favsChanged := true
        }
    }

    static Apply(it, cat, trig, txt, female := "", sendNow := -1, enable := false) {
        if !this.hold
            return this.Change([it], () => this.Apply(it, cat, trig, txt, female, sendNow, enable))
        if enable
            it.off := false
        oldKey := it.cat "|" it.trig
        it.cat := cat
        it.trig := trig
        it.alt := ConvLayout(trig)
        if !it.fn || it.live
            it.txt := txt
        cleanText := it.txt
        legacyEnter := this.TakeEnter(&cleanText)
        it.txt := cleanText
        it.sendNow := sendNow = -1 ? legacyEnter : sendNow
        it.female := female
        it.edited := it.custom ? false : this.Changed(it)
        this.MoveFav(oldKey, it)
        return true
    }

    static SetOff(it, off) {
        if !off && !this.hold && this.Find(it.trig, it.uid) {
            Toast("Триггер уже занят")
            return false
        }
        if !this.hold
            return this.Change([it], () => this.SetOff(it, off))
        it.off := off ? true : false
        return true
    }

    static Reset(it, notify := true) {
        if !this.hold
            return this.Change([it], () => this.Reset(it, notify))
        if it.custom
            return false
        if this.Find(it.o.trig, it.uid) {
            if notify
                Toast("Триггер уже занят")
            return false
        }
        oldKey := it.cat "|" it.trig
        it.cat := it.o.cat
        it.trig := it.o.trig
        it.alt := ConvLayout(it.trig)
        if !it.fn || it.live
            it.txt := it.o.txt
        it.sendNow := it.o.sendNow
        it.female := ""
        it.edited := false
        it.off := false
        this.MoveFav(oldKey, it)
        return true
    }

    static Remove(it) {
        if !this.hold
            return this.Change([it], () => this.Remove(it))
        if !it.custom {
            origin := it.o.cat "|" it.o.trig
            this.Deleted[origin] := [it.o.cat, it.o.trig]
            this.Hidden[origin] := it
            if this.Mods.Has(origin)
                this.Mods.Delete(origin)
        }
        for i, x in this.All {
            if x.uid = it.uid {
                this.All.RemoveAt(i)
                break
            }
        }
        key := it.cat "|" it.trig
        this.links.Push([key, ""])
        if Cfg.Favs.Has(key) {
            Cfg.Favs.Delete(key)
            this.favsChanged := true
        }
        return true
    }

    static RestoreDeleted(key) {
        it := this.Hidden[key]
        this.Hidden.Delete(key)
        this.Deleted.Delete(key)
        this.All.Push(it)
        return it
    }

    static BatchReset(items) {
        if !this.hold {
            result := this.Change(items, () => this.BatchReset(items))
            return result ? result : {ok: false, restored: 0, skipped: 0}
        }
        restored := 0, skipped := 0
        for it in items {
            key := it.o.cat "|" it.o.trig
            if !it.custom && this.Hidden.Get(key, 0) = it {
                if this.Find(it.o.trig, it.uid) {
                    skipped++
                    continue
                }
                ; A deleted trigger no longer owns its old favorites or macro links.
                it.cat := it.o.cat, it.trig := it.o.trig
                this.RestoreDeleted(key)
            } else if this.Kind(it) != "mod"
                continue
            if this.Reset(it, false)
                restored++
            else
                skipped++
        }
        return {ok: true, restored: restored, skipped: skipped}
    }

    static Batch(items, dest := "") {
        if !this.hold
            return this.Change(items, () => this.Batch(items, dest))
        for it in items {
            if dest = ""
                this.Remove(it)
            else if it.cat != dest
                this.Apply(it, dest, it.trig, it.txt, it.female, it.sendNow)
        }
        return true
    }

    static AddNew(cat, trig, txt, female := "", sendNow := -1) {
        return this.Change([], () => this.NewCustom(cat, trig, txt, female, sendNow))
    }
}

HS_LIST := []
TrgStore.Load()
if TrgStore.readFailed
    MsgBox("Файл triggers.txt повреждён или недоступен. Сохранение триггеров отключено. Проверьте файл и перезапустите биндер.", "Триггеры", "Icon!")

GenderReply(it) => (Cfg.Gender = 2) ? (it.female != "" ? it.female : GenderDraft(it.txt, 2)) : it.txt

GenderDraft(text, target) {
    static words := [["вынужден", "вынуждена"], ["согласен", "согласна"], ["готов", "готова"]
        , ["я выдал", "я выдала"], ["предупредил", "предупредила"], ["понял", "поняла"]
        , ["видел", "видела"], ["слышал", "слышала"], ["увидел", "увидела"], ["ответил", "ответила"]
        , ["проверил", "проверила"], ["сделал", "сделала"], ["рассмотрел", "рассмотрела"]
        , ["передал", "передала"], ["написал", "написала"]
        , ["сказал", "сказала"], ["решил", "решила"], ["закрыл", "закрыла"]
        , ["отправил", "отправила"], ["посмотрел", "посмотрела"]]
    for pair in words {
        from := pair[target = 2 ? 1 : 2], to := pair[target]
        text := RegExReplace(text, "(?<![А-Яа-яЁё])" from "(?![А-Яа-яЁё])", to)
        text := RegExReplace(text, "(?<![А-Яа-яЁё])" StrUpper(SubStr(from, 1, 1)) SubStr(from, 2) "(?![А-Яа-яЁё])"
            , StrUpper(SubStr(to, 1, 1)) SubStr(to, 2))
    }
    if target = 2 {
        text := RegExReplace(text, "((?<![А-Яа-яЁё])[Яя]\s+(?:не\s+)?[А-Яа-яЁё]{3,}л)ся(?![А-Яа-яЁё])", "$1ась")
        text := RegExReplace(text, "((?<![А-Яа-яЁё])[Яя]\s+(?:не\s+)?[А-Яа-яЁё]{3,}л)(?![А-Яа-яЁё])", "$1а")
        text := RegExReplace(text, "^Наказал\.", "Наказала.")
    } else {
        text := RegExReplace(text, "((?<![А-Яа-яЁё])[Яя]\s+(?:не\s+)?[А-Яа-яЁё]{3,}л)ась(?![А-Яа-яЁё])", "$1ся")
        text := RegExReplace(text, "((?<![А-Яа-яЁё])[Яя]\s+(?:не\s+)?[А-Яа-яЁё]{3,}л)а(?![А-Яа-яЁё])", "$1")
        text := RegExReplace(text, "^Наказала\.", "Наказал.")
    }
    return text
}




HS(cat, trig, text) {
    TrgStore.AddBuilt(cat, trig, text, 0)
}

HSF(cat, trig, desc, fn) {
    TrgStore.AddBuilt(cat, trig, desc, fn)
}


Fill(text) {
    text := StrReplace(text, "%dis%", Cfg.Dis)
    text := StrReplace(text, "%gadis%", Cfg.DisGA)
    text := StrReplace(text, "%zgadis%", Cfg.DisZGA)
    text := StrReplace(text, "%chdis%", Cfg.DisCH)
    text := StrReplace(text, "%gender%", Cfg.Suffix)
    text := StrReplace(text, "%Dimension%", Cfg.Dimension)
    return text
}

SayEN(text, target) {
    GameText(Fill(text), "", target)
}

HSL(cat, trig, text, fn, sendNow := false) {
    TrgStore.AddBuilt(cat, trig, text, fn, true, sendNow)
}

DiscordReplies() {
    for r in [
        [[".дс"], "Предоставьте видео доказательство мне в личные сообщения дискорда:  %dis% ."],
        [[".дс2"], "Предоставьте видеодоказательство любому администратору в личные сообщения дискорда."],
        [[".га"], "Обратитесь в личные сообщения дискорда к главному администратору: %gadis% ."],
        [[".зга"], "Обратитесь в личные сообщения дискорда к заместителю главного администратора: %zgadis% ."],
        [[".дчх"], "Обратитесь в личные сообщения дискорда к следящему за младшей администрацией: %chdis% ."],
        [[".адз"], "Данный администратор сейчас занят другим делом или отошел от компьютера на короткое время, напишите ему в личные сообщения в дискорде."],
        [[".адс"], "Данный администратор сейчас отсутствует на сервере, напишите ему в личные сообщения в дискорде."],
        [[".дсс"], "Обратитесь ко мне в личные сообщения дискорда: %dis%."]
    ] {
        for trig in r[1]
            HSL("Дискорд", trig, r[2], SayEN)
    }
}

Reply_Hello(msg, target) {
    GameText(Fill(msg), "", target)
    if GameActive() = target && target
        Counter.Add(1)
}

Snow() {
    guard := ChatInput.Take()
    if !guard
        return
    Sleep(200)
    GameText("/setweatherlocal extrasunny", "{Enter}")
    Sleep(600)
    GameInput("{sc014}")
    Sleep(200)
    GameText("/togglesnow 0", "{Enter}")
}

RegisterLiveHotstrings() {
    DiscordReplies()
    for t in [".ку"]
        HSL("Репорты", t, "Приветствую, иду, ожидайте.", Reply_Hello, true)
    HSF("Команды", "/snow", "погода extrasunny + /togglesnow 0", (*) => Snow())
    for ev in EventDefs()
        RegisterEvent(ev)
}

RegisterEvent(ev) {
    HSF("Мероприятия", ev.trig, "макрос МП «" ev.title "»", (*) => RunEvent(ev.lines))
}


PopupPages() {
    k := (i) => (Cfg.Keys.Get(i, "") = "" ? "" : LatinKey.Pretty(Cfg.Keys[i]))
    p := Map()
    p["main"] := {title: "Быстрое меню", ic: "bolt", items: [
        {ic: "set", tx: "Настройки", fn: () => Settings.Show()},
        {ic: "keys", tx: "Команды при входе", hint: k(1), fn: () => Act_Vhod()},
        {ic: "plus", tx: "+1 репорт", hint: k(3), fn: () => Act_RepPlus()},
        {ic: "minus", tx: "−1 репорт", hint: k(2), fn: () => Act_RepMinus()},
        {ic: "ev", tx: "Мероприятия", go: "events"},
        {ic: "user", tx: "Фам-таймеры", go: "fam"},
        {ic: "iss", tx: "Выдача", hint: k(8), fn: () => Act_Issue()},
        {ic: "cheat", tx: "Памятка", fn: () => Settings.Show("cheat")},
        {ic: "list", tx: "Ещё", go: "more"}
    ]}
    p["events"] := {title: "Мероприятия", ic: "ev", items: [
        {ic: "search", tx: "Прятки", fn: () => RunEvent(EventDefs()[1].lines)},
        {ic: "msg", tx: "Дерби - объявление", fn: () => RunEvent(EventDefs()[2].lines)},
        {ic: "msg", tx: "Вышибалы - объявление", fn: () => RunEvent(EventDefs()[3].lines)},
        {ic: "msg", tx: "Анекдоты", fn: () => RunEvent(EventDefs()[4].lines)},
        {ic: "eye", tx: "Экстрасенсы", fn: () => RunEvent(EventDefs()[5].lines)},
        {ic: "pin", tx: "Стрелы - ТП-серия", hint: k(4), fn: () => Act_Strel()},
        {ic: "pin", tx: "Дерби - ТП-серия", hint: k(6), fn: () => Act_Derb()},
        {ic: "pin", tx: "Вышибалы - ТП-серия", hint: k(7), fn: () => Act_Vb()},
        {ic: "pin", tx: "AR - ТП-серия", hint: k(5), fn: () => Act_AR()}
    ]}
    p["fam"] := {title: "Фам-таймеры", ic: "user", items: [
        {ic: "play", tx: "/startfamtimer", hint: k(10), fn: () => Act_FamStart()},
        {ic: "list", tx: "/listfamtimers", hint: k(11), fn: () => Act_FamList()},
        {ic: "stop", tx: "/stopfamtimer", hint: k(12), fn: () => Act_FamStop()},
        {ic: "reload", tx: "/continuefamtimer", hint: k(13), fn: () => Act_FamContinue()},
        {ic: "trash", tx: "/deletefamtimer", hint: k(14), fn: () => Act_FamDelete()},
        {ic: "check", tx: "/feventon", hint: k(15), fn: () => Act_FEventOn()},
        {ic: "close", tx: "/feventoff", hint: k(16), fn: () => Act_FEventOff()}
    ]}
    p["more"] := {title: "Ещё", ic: "list", items: [
        {ic: "clothes", tx: "ПГО · Одежда", fn: () => Settings.Show("pgo")},
        {ic: "table", tx: "Счётчик: показать / скрыть", fn: () => Overlay.Toggle()},
        {ic: "eye", tx: "Выйти из спека", fn: () => Act_SpecOff()},
        {ic: "reload", tx: "Перезапуск", hint: "Ctrl+F9", fn: () => Reload()},
        {ic: "power", tx: "Выход", hint: "Ctrl+F10", fn: () => ExitApp()}
    ]}
    return p
}

PopupKey(n) {
    Hotkey(String(n), (*) => Popup.Pick(n))
    Hotkey("Numpad" n, (*) => Popup.Pick(n))
}

MoveMenuSelection(menuObj, d) {
    n := menuObj.items.Length
    if !n
        return
    i := menuObj.sel ? menuObj.sel + d : (d > 0 ? 1 : n)
    menuObj.Select(i < 1 ? n : i > n ? 1 : i)
}

MenuHover(menuObj, i, hot) {
    if hot
        menuObj.Select(i)
}

TransientActivate(w, l, msg, hwnd) {
    if w & 0xFFFF
        return
    for dlg in [Popup, CatMenu, ColorPick] {
        if dlg.g && dlg.g.Hwnd = hwnd {
            ; Finish activation before destroying the previous window.
            SetTimer(CloseInactive.Bind(dlg, dlg.g), -1)
            return
        }
    }
}

CloseInactive(dlg, g) {
    if dlg.g != g || WinActive("ahk_id " g.Hwnd)
        return
    if dlg = Popup
        Popup.Hide()
    else if dlg = CatMenu
        CatMenu.Hide(false)
    else
        ColorPick.Close(true)
}

class Popup {
    static W := 330, ROW_H := 39, HEAD_H := 48, FOOT_H := 34, PAD_T := 10, PAD_B := 8, MAX_ALPHA := 242
    static g := 0, rows := [], items := []
    static page := "main", sel := 0, alpha := 0
    static visible := false, prev := 0, ax := 0, ay := 0
    static fadeTimer := () => Popup.Fade()

    static IsActive() => this.visible && this.g && WinActive("ahk_id " this.g.Hwnd)

    static Init() {
        HotIf((*) => Popup.IsActive())
        loop 9
            PopupKey(A_Index)
        Hotkey("0", (*) => Popup.Pick(10))
        Hotkey("Numpad0", (*) => Popup.Pick(10))
        Hotkey("Up", (*) => MoveMenuSelection(Popup, -1))
        Hotkey("Down", (*) => MoveMenuSelection(Popup, 1))
        Hotkey("Enter", (*) => Popup.Pick(Popup.sel))
        Hotkey("NumpadEnter", (*) => Popup.Pick(Popup.sel))
        Hotkey("BackSpace", (*) => (Popup.page != "main" ? Popup.Open("main") : 0))
        HotIf()
    }

    static Toggle() {
        if this.visible
            this.Hide()
        else
            this.Open("main")
    }

    static Open(page := "main") {
        if !this.visible {
            this.prev := WinExist("A")
            MouseGetPos(&mx, &my)
            sc := A_ScreenDPI / 96
            this.ax := mx - Round(this.W * sc / 2)
            this.ay := my - 20
            this.alpha := 0
        }
        first := !this.visible
        this.Build(page, first)
        this.visible := true
        if first && Motion.enabled
            SetTimer(this.fadeTimer, 15)
        SetTimer(CloseInactive.Bind(this, this.g), -400)
    }

    static Build(page, first) {
        this.Teardown()
        pg := PopupPages()[page]
        this.page := page
        this.items := pg.items
        n := pg.items.Length
        W := this.W
        sub := page != "main"
        bodyH := this.PAD_T + n * this.ROW_H + this.PAD_B
        totalH := this.HEAD_H + bodyH + this.FOOT_H

        g := Gui("+AlwaysOnTop -Caption +Border +ToolWindow +E0x80000")
        g.BackColor := UI.SIDEBG
        g.MarginX := 0, g.MarginY := 0

        head := g.Add("Text", Format("x0 y0 w{} h{} +0xE +0x100", W, this.HEAD_H), "")
        head.GetPos(, , &hw, &hh)
        Gfx.SetImage(head, Gfx.PopHeadBitmap(hw, hh, pg.title, pg.ic, sub))
        clsFn := (*) => Popup.Hide()
        bCls := UI.Btn(g, W - 40, 0, 40, this.HEAD_H - 1, "", clsFn, "close", Th.c.bar)
        btns := [[bCls, clsFn]]
        if sub {
            backFn := (*) => Popup.Open("main")
            bBack := UI.Btn(g, 0, 0, 40, this.HEAD_H - 1, "", backFn, "back", Th.c.bar)
            btns.Push([bBack, backFn])
        }
        UI.Drag(head, g, btns)

        this.rows := []
        y0 := this.HEAD_H + this.PAD_T
        for i, it in pg.items {
            r := g.Add("Text", Format("x8 y{} w{} h{} +0xE +0x100", y0 + (i - 1) * this.ROW_H, W - 16, this.ROW_H - 3), "")
            r.OnEvent("Click", Popup.Pick.Bind(Popup, i))
            r.OnEvent("DoubleClick", Popup.Pick.Bind(Popup, i))
            this.rows.Push(r)
            Hover.Add(r, MenuHover.Bind(this, i))
        }
        loop n
            this.Paint(A_Index, false)

        foot := g.Add("Text", Format("x0 y{} w{} h{} +0xE", this.HEAD_H + bodyH, W, this.FOOT_H), "")
        foot.GetPos(, , &fw, &fh)
        ftxt := sub ? "Esc - закрыть  •  Backspace - назад  •  цифры" : "Esc - закрыть  •  цифры 1–9, 0 - быстрый выбор"
        Gfx.SetImage(foot, Gfx.PopFootBitmap(fw, fh, ftxt))

        UI.Frame(g)
        g.OnEvent("Escape", (*) => Popup.Hide())

        sc := A_ScreenDPI / 96
        x := this.ax, y := this.ay
        loop MonitorGetCount() {
            MonitorGetWorkArea(A_Index, &l, &t, &r2, &b)
            if (this.ax + Round(W * sc / 2) >= l && this.ax + Round(W * sc / 2) < r2) {
                x := Max(l, Min(x, r2 - Round(W * sc) - 10))
                y := Max(t, Min(y, b - Round(totalH * sc) - 10))
                break
            }
        }
        UI.Alpha(g, first && Motion.enabled ? 0 : this.MAX_ALPHA)
        if !first || !Motion.enabled
            this.alpha := this.MAX_ALPHA
        this.g := g
        this.sel := 0
        g.Show("x" x " y" y " w" W " h" totalH)
        Hover.Start(g)
    }

    static Teardown(fade := false) {
        if this.g {
            try Hover.Stop(this.g)
            try Hover.RemoveGui(this.g)
            if fade {
                UI.Forget(this.g, false)
                try Motion.Close(this.g, this.alpha)
            } else {
                UI.Forget(this.g)
                try this.g.Destroy()
            }

            this.g := 0
        }
    }

    static Hide() {
        if !this.visible
            return
        this.visible := false
        SetTimer(this.fadeTimer, 0)
        this.Teardown(true)
    }

    static Select(i) {
        if i = this.sel
            return
        if this.sel
            this.Paint(this.sel, false)
        this.sel := i
        if i
            this.Paint(i, true)
    }

    static Paint(i, sel) {
        try {
            it := this.items[i]
            r := this.rows[i]
            r.GetPos(, , &pw, &ph)
            lbl := IsObject(it.tx) ? it.tx() : it.tx
            hint := it.HasOwnProp("hint") ? it.hint : ""
            on := it.HasOwnProp("on") && it.on()
            Gfx.SetImage(r, Gfx.PopRowBitmap(pw, ph, it.ic, lbl, hint, it.HasOwnProp("go"), on, sel))
        }
    }

    static Pick(i, *) {
        if i < 1 || i > this.items.Length
            return
        it := this.items[i]
        if it.HasOwnProp("go") {
            this.Open(it.go)
            return
        }
        prev := this.prev
        this.Hide()
        Sleep(120)
        if prev {
            try WinActivate("ahk_id " prev)
        }
        Sleep(60)
        fn := it.fn
        try
            fn()
        catch as e
            MsgBox("Не удалось выполнить:`n" e.Message, "Ошибка", 16)
    }

    static Fade() {
        this.alpha := Min(this.alpha + Round(35 * 110 / Max(1, Motion.Duration("Windows", 110))), this.MAX_ALPHA)
        if this.alpha = this.MAX_ALPHA || !this.g
            SetTimer(this.fadeTimer, 0)
        if this.g
            UI.Alpha(this.g, this.alpha)
    }
}



class Winter {
    static enabled := true, background := 0, card := 75
    static count := 144, speed := 100, fallTime := 0, lastFrame := 0
    static garland := 2
    static presets := Map("count", [48, 144, 264], "speed", [50, 100, 150], "garland", [1, 2, 3])

    static Nearest(key, value) {
        choices := this.presets[key]
        best := 2
        for i, candidate in choices
            if Abs(candidate - value) < Abs(choices[best] - value)
                best := i
        return best
    }

    static Load() {
        this.enabled := !!ReadInt("Winter", "Enabled", 0)
        this.garland := this.Nearest("garland", ReadInt("Winter", "GarlandMode", 2))
        this.count := this.presets["count"][this.Nearest("count", ReadInt("Winter", "Count", 144))]
        this.speed := this.presets["speed"][this.Nearest("speed", ReadInt("Winter", "Speed", 100))]
        this.background := Max(0, Min(100, ReadInt("Winter", "BackgroundTransparency", 0)))
        this.card := Max(0, Min(100, ReadInt("Winter", "CardTransparency", 75)))
    }

    static Save() => SaveSettings(path => this.Write(path), "настройки снега")

    static Write(path) {
        IniWrite(this.garland, path, "Winter", "GarlandMode")
        IniWrite(this.count, path, "Winter", "Count")
        IniWrite(this.speed, path, "Winter", "Speed")
    }

    static cards := [], labels := [], surfaces := Map()

    static images := Map(), garlandCache := 0, frameDC := 0

    static DropImage(hwnd) {
        if this.images.Has(hwnd)
            this.DisposeCard(this.images.Delete(hwnd))
    }

    static DisposeCard(card) {
        DllCall("gdiplus\GdipDisposeImage", "Ptr", card.img)
        if card.overlay
            DllCall("gdiplus\GdipDisposeImage", "Ptr", card.overlay)
    }

    static ClearImages() {
        for h, card in this.images
            this.DisposeCard(card)
        this.images.Clear()
        if this.frameDC {
            DllCall("DeleteDC", "Ptr", this.frameDC)
            this.frameDC := 0
        }
    }

    static CardImage(h) {
        if this.images.Has(h)
            return this.images[h]
        hb := DllCall("SendMessageW", "Ptr", h, "UInt", 0x173, "Ptr", 0, "Ptr", 0, "Ptr")
        img := 0
        if !hb || DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", hb, "Ptr", 0, "Ptr*", &img)
            return 0
        return this.images[h] := {img: img, overlay: 0}
    }

    static AddCards(controls*) {
        for c in controls {
            this.cards.Push(c)
            this.surfaces[c.Hwnd] := true
        }
    }

    static AddLabel(c, color, center := false) {
        this.labels.Push({ctrl: c, color: color, flags: center ? 0x825 : 0x824})
        this.surfaces[c.Hwnd] := true
    }

    static Composes(hwnd) => this.enabled && this.lastFrame && this.surfaces.Has(hwnd)

    ; Windows can repaint a static control independently after text or visibility
    ; changes. Let the next animation frame paint its text and flakes together.
    static OnPaint(hwnd) {
        if this.Composes(hwnd) {
            DllCall("ValidateRect", "Ptr", hwnd, "Ptr", 0)
            return 0
        }
    }

    static flakes := [], timer := ObjBindMethod(Winter, "Tick")
    static ResizeFlakes() {
        if this.flakes.Length > this.count
            this.flakes.Length := this.count
        while this.flakes.Length < this.count {
            z := Random(0.0, 1.0)
            this.flakes.Push({x: Random(0, Settings.W - 1), y: Random(0, Settings.H - 1), phase: Random(0.0, 6.28),
                speed: 17 + z * 32, r: 0.8 + z * 1.6, alpha: Round(64 + z * 130)})
        }
    }

    static Start() {
        if this.enabled
            this.ResizeFlakes()
        else
            this.ClearImages()
        this.lastFrame := 0
        this.Tick()
        SetTimer(this.timer, this.enabled ? 40 : 0)
    }

    static Tick() {
        if !Settings.CanPaint()
            return
        this.RenderFrame()
    }

    static RenderFrame() {
        ; Keep the source bitmaps alive until this frame has been copied.
        previous := A_IsCritical
        Critical()
        try this.PaintFrame()
        finally Critical(previous)
    }

    static PaintFrame() {
        t := A_TickCount / 1000
        ; Integrate only new time so changing speed never jumps the flakes.
        if this.enabled && this.lastFrame
            this.fallTime += Max(0, Min(0.15, t - this.lastFrame)) * this.speed / 100
        this.lastFrame := t
        Gfx.SetImage(Settings.chrome[1], Gfx.Render(Settings.W, Settings.HEADH,
            (cx) => Winter.Draw(cx, t, true), Th.c.bar))
        regions := []
        frame := Gfx.Render(Settings.W, Settings.H - Settings.HEADH,
            (cx) => Winter.Body(cx, t, regions), Th.c.bg, true)
        if frame {
            if this.enabled
                this.Present(frame, regions)
            Gfx.SetImage(Settings.snowBg, frame)
        }
    }

    static Region(c) {
        c.GetPos(&x, &y, &w, &h)
        return {ctrl: c, x: Gfx.Px(x), y: Gfx.Px(y - Settings.HEADH), w: Gfx.Px(w), h: Gfx.Px(h)}
    }

    ; Reuse the current animation time. Update the backing bitmap before the
    ; page is exposed, leaving the title bar and the rest of the sidebar alone.
    static UpdatePage(buttons, rc, changed := 0) {
        bg := Settings.snowBg.Hwnd
        x := NumGet(rc, 0, "Int")
        y := NumGet(rc, 4, "Int") - Gfx.Px(Settings.HEADH)
        w := NumGet(rc, 8, "Int") - x
        h := NumGet(rc, 12, "Int") - NumGet(rc, 4, "Int")
        regions := []
        t := this.lastFrame
        ; Category titles are separate controls above the content rectangle.
        top := changed ? Gfx.Px(54) - Gfx.Px(Settings.HEADH) : y
        frame := Gfx.Render(Settings.W, Settings.H - Settings.HEADH,
            (cx) => Winter.Body(cx, t, regions, buttons, top), Th.c.bg, true)
        if !frame
            return
        try {
            retained := DllCall("SendMessageW", "Ptr", bg, "UInt", 0x173, "Ptr", 0, "Ptr", 0, "Ptr")
            if retained {
                src := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
                dst := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
                a := DllCall("SelectObject", "Ptr", src, "Ptr", frame, "Ptr")
                b := DllCall("SelectObject", "Ptr", dst, "Ptr", retained, "Ptr")
                DllCall("BitBlt", "Ptr", dst, "Int", x, "Int", y, "Int", w,
                    "Int", h, "Ptr", src, "Int", x, "Int", y, "UInt", 0xCC0020)
                DllCall("SelectObject", "Ptr", dst, "Ptr", b)
                DllCall("SelectObject", "Ptr", src, "Ptr", a)
                DllCall("DeleteDC", "Ptr", dst)
                DllCall("DeleteDC", "Ptr", src)
            }
            if changed {
                for ctrl in changed {
                    if ctrl.Visible && !this.Composes(ctrl.Hwnd)
                        DllCall("RedrawWindow", "Ptr", ctrl.Hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x101)
                }
            }
            ; Invalidate first, then exclude snow surfaces before forcing WM_PAINT.
            ; RedrawWindow with RDW_UPDATENOW bypasses the message queue.
            hwnd := Settings.g.Hwnd
            DllCall("RedrawWindow", "Ptr", hwnd, "Ptr", rc, "Ptr", 0, "UInt", 0x81)
            if this.enabled {
                for r in regions
                    DllCall("ValidateRect", "Ptr", r.ctrl.Hwnd, "Ptr", 0)
                for label in this.labels
                    if label.ctrl.Visible
                        DllCall("ValidateRect", "Ptr", label.ctrl.Hwnd, "Ptr", 0)
            }
            DllCall("RedrawWindow", "Ptr", hwnd, "Ptr", rc, "Ptr", 0, "UInt", 0x180)
            if this.enabled
                this.Present(frame, regions, top, y + h)
        } finally DllCall("DeleteObject", "Ptr", frame)
    }

    static DrawHint(cx) {
        if Settings.cur = "set" || Settings.cur = "ev" || Settings.cur = "iss" || Settings.cur = "clicker" || (Settings.cur = "themes" && ThemePage.sub = "animations") {
            fh := (Settings.STRIP - 1) * cx.s
            hint := Settings.cur = "iss" ? "Пауза и клавиша сохраняются автоматически. Команды - по кнопке." : "Изменения сохраняются автоматически"
            Gfx.TextAtY(cx.gr, cx.fs, hint, 221 * cx.s, cx.h - fh, fh, Th.c.dim)
        }
    }

    static Body(cx, t, regions, buttons := 0, top := 0) {
        ; Preserve the theme's exact fills below the snow. Redraw foreground details above it.
        side := Gfx.Px(Settings.SIDE)
        footerY := Settings.cur = "main" || (Settings.cur = "cheat" && Settings.hsMode = "grid") ? cx.h : Gfx.Px(Settings.H - Settings.HEADH - Settings.STRIP)
        Gfx.Rect(cx.gr, 0, 0, side, cx.h, Th.c.side)
        Gfx.Rect(cx.gr, side, footerY, cx.w - side, cx.h - footerY, Th.c.bar)
        if !this.enabled
            return this.DrawHint(cx)
        bgAlpha := Round(255 * this.background / 100) << 24
        for c in this.cards {
            if !c || !c.Visible
                continue
            r := this.Region(c)
            if r.y + r.h <= top || (buttons && r.x < side && !buttons.Has(c.Hwnd))
                continue
            r.card := this.CardImage(c.Hwnd)
            if !r.card
                continue
            regions.Push(r)
            DllCall("gdiplus\GdipDrawImageRectI", "Ptr", cx.gr, "Ptr", r.card.img,
                "Int", r.x, "Int", r.y, "Int", r.w, "Int", r.h)
        }
        this.Draw(cx, t, false)
        if bgAlpha {
            for r in regions {
                DllCall("gdiplus\GdipSetClipRectI", "Ptr", cx.gr, "Int", r.x, "Int", r.y,
                    "Int", r.w, "Int", r.h, "Int", 4)
            }
            Gfx.Rect(cx.gr, 0, 0, side, cx.h, (Th.c.side & 0xFFFFFF) | bgAlpha)
            Gfx.Rect(cx.gr, side, 0, cx.w - side, footerY, (Th.c.bg & 0xFFFFFF) | bgAlpha)
            Gfx.Rect(cx.gr, side, footerY, cx.w - side, cx.h - footerY, (Th.c.bar & 0xFFFFFF) | bgAlpha)
            DllCall("gdiplus\GdipResetClip", "Ptr", cx.gr)
        }
        this.DrawHint(cx)
        for r in regions {
            card := r.card
            if !card.overlay || card.w != r.w || card.h != r.h || card.bg != bgAlpha || card.alpha != this.card
                this.PrepareOverlay(card, r, side, footerY, bgAlpha)
            DllCall("gdiplus\GdipDrawImageRectI", "Ptr", cx.gr, "Ptr", card.overlay ? card.overlay : card.img,
                "Int", r.x, "Int", r.y, "Int", r.w, "Int", r.h)
        }
    }

    ; Only flat theme fills let snow through. Reuse the premultiplied foreground.
    static PrepareOverlay(card, r, side, footerY, bgAlpha) {
        if card.overlay
            DllCall("gdiplus\GdipDisposeImage", "Ptr", card.overlay)
        card.overlay := 0
        alpha := Round(255 * this.card / 100) << 24
        menu := r.x < side && r.ctrl != Settings.sideCard
        if r.ctrl = Settings.gridc || r.ctrl = Settings.hs || r.ctrl = PgoPage.cv
            || r.ctrl = TrgPage.cv || r.ctrl = ThemePage.cv || r.ctrl = MyBinds.cv
            fills := [Th.c.bg, Th.c.card, Th.c.field]
        else if menu
            fills := [Th.c.side, Th.c.sel, Th.c.hoverFill]
        else
            fills := r.y >= footerY ? [Th.c.bar] : [Th.c.bg, Th.c.card]
        colors := Buffer(8 * fills.Length)
        for i, fill in fills {
            opacity := i = 1 || menu ? bgAlpha : alpha
            NumPut("UInt", fill, "UInt", (fill & 0xFFFFFF) | opacity, colors, (i - 1) * 8)
        }
        bmp := 0, gr := 0, attr := 0
        try {
            if DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", r.w, "Int", r.h, "Int", 0, "Int", 0xE200B, "Ptr", 0, "Ptr*", &bmp)
                || DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gr)
                || DllCall("gdiplus\GdipCreateImageAttributes", "Ptr*", &attr)
                || DllCall("gdiplus\GdipSetImageAttributesRemapTable", "Ptr", attr, "Int", 1, "Int", 1,
                    "UInt", fills.Length, "Ptr", colors)
                || DllCall("gdiplus\GdipDrawImageRectRectI", "Ptr", gr, "Ptr", card.img,
                    "Int", 0, "Int", 0, "Int", r.w, "Int", r.h, "Int", 0, "Int", 0,
                    "Int", r.w, "Int", r.h, "Int", 2, "Ptr", attr, "Ptr", 0, "Ptr", 0)
                return
            card.w := r.w, card.h := r.h, card.bg := bgAlpha, card.alpha := this.card
            card.overlay := bmp, bmp := 0
        } finally {
            if attr
                DllCall("gdiplus\GdipDisposeImageAttributes", "Ptr", attr)
            if gr
                DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gr)
            if bmp
                DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
        }
    }

    static Present(frame, regions, top := 0, bottom := 0) {
        if !this.frameDC {
            this.frameDC := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
            if !this.frameDC
                return
            DllCall("SetBkMode", "Ptr", this.frameDC, "Int", 1)
        }
        dc := this.frameDC
        prev := DllCall("SelectObject", "Ptr", dc, "Ptr", frame, "Ptr")
        try {
            rc := Buffer(16)
            side := Gfx.Px(Settings.SIDE)
            for label in this.labels {
                c := label.ctrl
                if !c.Visible
                    continue
                r := this.Region(c)
                if r.y + r.h <= top || (top && r.x < side)
                    continue
                NumPut("Int", r.x, "Int", r.y, "Int", r.x+r.w, "Int", r.y+r.h, rc)
                font := DllCall("SendMessageW", "Ptr", c.Hwnd, "UInt", 0x31, "Ptr", 0, "Ptr", 0, "Ptr")
                old := DllCall("SelectObject", "Ptr", dc, "Ptr", font, "Ptr")
                rgb := label.color
                DllCall("SetTextColor", "Ptr", dc, "UInt", (rgb >> 16) | (rgb & 0xFF00) | ((rgb & 255) << 16))
                DllCall("DrawTextW", "Ptr", dc, "Str", c.Text, "Int", -1, "Ptr", rc, "UInt", label.flags)
                DllCall("SelectObject", "Ptr", dc, "Ptr", old)
                regions.Push(r)
            }
            ; Each child clips its own area, leaving buttons and inputs above it.
            for r in regions {
                skip := Max(0, top - r.y)
                height := (bottom ? Min(r.h, bottom - r.y) : r.h) - skip
                if height <= 0
                    continue
                h := r.ctrl.Hwnd
                dst := DllCall("GetDC", "Ptr", h, "Ptr")
                DllCall("BitBlt", "Ptr", dst, "Int", 0, "Int", skip, "Int", r.w, "Int", height,
                    "Ptr", dc, "Int", r.x, "Int", r.y + skip, "UInt", 0xCC0020)
                DllCall("ReleaseDC", "Ptr", h, "Ptr", dst)
            }
        } finally {
            DllCall("SelectObject", "Ptr", dc, "Ptr", prev)
        }
    }

    static GarlandLight(i, t) {
        if this.garland = 1
            return 1
        if this.garland = 2
            return 0.62 + 0.38 * Sin(t * (2.1 + Mod(i, 5) * 0.19) + i * 2.4)
        ; A soft crest crosses all 24 bulbs from left to right in three seconds.
        return 0.22 + 0.78 * (0.5 + 0.5 * Cos(6.283185 * (i / 24 - t / 3))) ** 5
    }

    static GarlandGeometry(cx) {
        global APP_VERSION
        s := cx.s, gr := cx.gr
        titleW := Gfx.TextSize(gr, Gfx.F(cx, 15, true), "MJBinder  v" APP_VERSION)[1]
        left := Max(180, 64 + titleW / s), span := (756 - left) / 4
        if span < 48
            return 0
        wire := []
        loop 97 {
            u := (A_Index - 1) / 24
            f := Mod(u, 1)
            wire.Push((left + span*u)*s, (4 + 68*f*(1-f))*s)
        }
        bulbs := []
        loop 24 {
            i := A_Index - 1
            f := (Mod(i, 6) + 0.5) / 6
            x := (left + span*(i+0.5)/6)*s, y := (4 + 68*f*(1-f))*s
            dx := (f - 0.5)*4*s
            bulbs.Push({x: x, y: y, dx: dx})
        }
        return {wire: Gfx.PointBuffer(wire), bulbs: bulbs, scale: s}
    }

    static DrawGarland(cx, t) {
        static colors := [0xFFB32C, 0xFF5058, 0x32F592, 0x42CFFF]
        s := cx.s, gr := cx.gr
        if !this.garlandCache || this.garlandCache.scale != s
            this.garlandCache := this.GarlandGeometry(cx)
        if !this.garlandCache
            return
        pen := Gfx.Pen(Th.dark ? 0xFF28513E : 0xFF39775D, 1.15*s)
        try Gfx.Poly(gr, pen, this.garlandCache.wire)
        finally DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
        brush := Gfx.Brush(0)
        try {
            for bulb in this.garlandCache.bulbs {
                i := A_Index - 1
                x := bulb.x, y := bulb.y, dx := bulb.dx
                rgb := colors[Mod(i, 4)+1], light := this.GarlandLight(i, t)
                Gfx.Line(gr, x, y, x+dx, y+5*s, 0xFF224032, 2.6*s)
                x += dx, y += 9*s
                loop 6 {
                    r := (14 - A_Index*1.8)*s
                    glow := Round(light*light*(3 + A_Index*A_Index)) << 24
                    Gfx.FillEllipse(gr, x-r, y-r, 2*r, glow | rgb, brush)
                }
                Gfx.Line(gr, x, y-2*s, x+dx, y+2*s, (Round(70+185*light) << 24) | rgb, 4.8*s)
                Gfx.Line(gr, x, y-1.6*s, x+dx, y+1.4*s, (Round(235*light) << 24) | 0xFFFFFF, 1.9*s)
            }
        } finally DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
    }

    static Draw(cx, t, header) {
        s := cx.s, gr := cx.gr
        if header
            Gfx.DrawHead(cx)
        if !this.enabled
            return
        for f in this.flakes {
            y := Mod(f.y + this.fallTime * f.speed, Settings.H + 12) - 6
            y -= header ? 0 : Settings.HEADH
            if y < -5 || y > cx.h / s + 5
                continue
            x := f.x + 13 * Sin(t * 0.83 + f.phase) + 5 * Sin(t * 1.4 + f.phase)
            if header && x < 190
                continue
            alpha := header ? Round(f.alpha * (100 - this.background) / 100) : f.alpha
            color := (alpha << 24) | (Th.dark ? 0xE5F6FF : 0x619ACA)
            r := f.r * s
            if f.r > 2.12 {
                loop 3 {
                    a := f.phase + t * 0.45 + A_Index * 1.0472
                    dx := Cos(a) * r * 1.6, dy := Sin(a) * r * 1.6
                    Gfx.Line(gr, x*s-dx, y*s-dy, x*s+dx, y*s+dy, color, 1.2*s)
                }
            } else
                Gfx.FillEllipse(gr, x*s-r, y*s-r, 2*r, color)
        }
        if header {
            this.DrawGarland(cx, t)
            static caps := [], width := 0, scale := 0
            if width != cx.w || scale != s {
                caps := []
                loop 3 {
                    offset := (A_Index - 1) * 1.3
                    pts := [0, -s, cx.w, -s]
                    loop Ceil(cx.w / (2*s)) + 1 {
                        x := Max(0, cx.w / s - (A_Index - 1) * 2)
                        depth := 6 + 1.3*Sin(x/18) + Sin(x/7) + 4*Max(0, Sin(x/33))**6
                        pts.Push(x*s, (Min(depth, x > 765 ? 6 : 13) - offset)*s)
                    }
                    caps.Push(Gfx.PointBuffer(pts))
                }
                width := cx.w, scale := s
            }
            for i, tint in [0xFF92BCD9, 0xFFD8EEFF, 0xFFFAFDFF]
                Gfx.FillPoly(gr, caps[i], tint)
        }
    }
}

class Settings {
    static snowBg := 0
    static W := 860, H := 600, SIDE := 196, HEADH := 44, STRIP := 34
    static X0 := 220, CW := 616
    static g := 0, pg := [], pages := Map(), f := Map()
    static keyNames := Map("reportKey", "Кликер репортов", "scannerKey", "Сканер статиков", "menukey", "Быстрое меню", "clickerKey", "Кнопка кликера",
        "k1", "Команды при входе", "k2", "Убрать −1 репорт", "k3", "Добавить +1 репорт",
        "k4", "Стрелы", "k5", "Серия AR", "k6", "Дерби", "k7", "Вышибалы", "k8", "Клавиша выдачи",
        "k10", "/startfamtimer", "k11", "/listfamtimers", "k12", "/stopfamtimer", "k13", "/continuefamtimer",
        "k14", "/deletefamtimer", "k15", "/feventon", "k16", "/feventoff")
    static items := [], chrome := [], cur := "main"
    static SIDE_ITEM_H := 36, sideY := 0, sideGap := 0, sideGaps := [], KEY_ROW := 50
    static defs := [["main", "main", "Главная"], ["binds", "keys", "Бинды"], ["cheat", "cheat", "Памятка"]
        , ["trig", "bolt", "Триггеры"], ["iss", "iss", "Выдача"], ["ev", "ev", "Ивенты"]
        , ["clicker", "play", "Автоматизация"], ["scanner", "search", "Сканер статиков"], ["pgo", "clothes", "ПГО одежда"]
        , ["themes", "palette", "Кастомизация"], ["set", "set", "Настройки"]]
    static cnt := 0, sideCard := 0
    static mainRep := 0, loginCard := 0, selDay := 0, hoverDay := 0, barRects := []
    static lgCv := 0, lgItems := [], lgOn := Map(), lgOff := 0, lgHot := 0, lgSt := 0
    static overlayMoveBtn := 0, overlayVisibilityBtn := 0
    static hsHead := 0, hsSub := 0, sf := 0, q := 0, qFocus := false, hsHintTop := 0, hsHints := 0
    static hs := 0, hsEnts := [], hsTotal := 0, hsOff := 0, hsHot := 0, hsSb := false
    static hsSel := 0, hsSec := "", hsChip := "all", hsTerms := [], hsAlt := "", hsRowsN := 0
    static hsChips := 0, hsChipList := [], hsChipRects := [], hsDet := 0
    static hsCopyBtn := 0, hsFavBtn := 0, hsMode := "grid", hsOpenTick := 0
    static hsSecs := []
    static gridc := 0, gridHot := 0, gridState := 0, gridOff := 0
    static bindRows := [], bindVisible := [], bindOff := 0, bindBar := 0
    static bindTab := 1, grpCmd := [], grpMy := [], bindSub := 0

    static Show(page := "") {
        if !this.g
            this.Build()
        else {
            if DllCall("IsIconic", "Ptr", this.g.Hwnd)
                this.g.Restore()
            this.g.Show()
        }
        this.ResumeTimers()
        if page != ""
            this.Go(page)
    }

    static Hide() {
        if !this.g
            return
        this.Freeze()
        ToolTip()
        this.g.Hide()
    }

    static Go(id, initial := false) {
        if !this.pages.Has(id)
            id := "main"
        if !initial && id = this.cur
            return
        previous := A_IsCritical
        Critical()
        try this.ShowSection(id, initial)
        finally Critical(previous)
    }

    static HideControls(controls) {
        for c in controls {
            c.Visible := false
            Motion.Stop(c.Hwnd)
            Winter.DropImage(c.Hwnd)
        }
    }

    static ShowSection(id, initial) {
        if id != "binds"
            MyBinds.StopCapture()
        reveal := 0
        if id != "trig" && TrgPage.pick
            reveal := TrgPage.EndPick(id = "binds")
        if id != "binds"
            MyBinds.sel := 0
        oldId := this.cur
        if oldId = "pgo" && id != "pgo"
            PgoPage.Pause()
        this.cur := id
        h := this.g.Hwnd
        buttons := Map()
        DllCall("SendMessageW", "Ptr", h, "UInt", 0xB, "Ptr", 0, "Ptr", 0)
        try {
            if !this.pages[id] {
                UI.ToBack(this.snowBg)
                this.BuildSection(id)
                UI.ApplyZ(this.pages[id])
            }
            if !initial
                this.HideControls(this.pages[oldId])
            for c in this.pages[id]
                c.Visible := true
            this.footerLine.Visible := id != "main" && (id != "cheat" || this.hsMode != "grid")
            for it in this.items
                if it.id = id
                    targetY := it.y
            if initial {
                this.sideY := targetY
                this.DrawSideGap()
            }
            for it in this.items {
                if initial || it.id = oldId || it.id = id {
                    if initial
                        this.SideDraw(it)
                    buttons[it.c.Hwnd] := true
                }
            }
            switch id {
                case "binds": this.BindTabApply(reveal)
                case "clicker": this.ClickerTabApply()
                case "scanner": this.ScannerTabApply()
                case "cheat": this.HsLayout()
                case "trig": TrgPage.OnShow()
                case "themes": ThemePage.OnShow()
                case "pgo": PgoPage.OnShow()
            }
        } finally DllCall("SendMessageW", "Ptr", h, "UInt", 0xB, "Ptr", 1, "Ptr", 0)
        Hover.Queue()
        ; Restore visibility after WM_SETREDRAW before testing whether the page can paint.
        if id = "pgo"
            PgoPage.Draw()
        targetReveal := id = "main" ? 0 : 1
        if initial {
            this.sideReveal := targetReveal
            this.SideRefresh()
        }
        if id = "main" && !initial
            this.MainRefresh()
        if initial {
            DllCall("RedrawWindow", "Ptr", h, "Ptr", 0, "Ptr", 0, "UInt", 0x185)
            return
        }
        rc := Buffer(16)
        NumPut("Int", Gfx.Px(this.SIDE), "Int", Gfx.Px(this.HEADH), "Int", Gfx.Px(this.W), "Int", Gfx.Px(this.H), rc)
        startY := this.sideY
        dur := this.CanPaint() ? Motion.Duration("Switches", 160) : 0
        Motion.Run("sideSelection", dur, p => Settings.SideFrame(startY + (targetY - startY)*p),
            replaced => !replaced && Settings.sideY != targetY && Settings.SideFrame(targetY))
        if id = "main" || oldId = "main" {
            startReveal := this.sideReveal
            ms := dur ? Round(Motion.Duration("Reports", 260) * Abs(targetReveal - startReveal)) : 0
            Motion.Run("sideReports", ms,
                p => Settings.RevealReports(startReveal + (targetReveal - startReveal)*p),
                replaced => !replaced && Settings.RevealReports(targetReveal))
        }
        for it in this.items
            if buttons.Has(it.c.Hwnd)
                this.SideDraw(it)
        Winter.UpdatePage(buttons, rc)
        if !Winter.enabled
            for hwnd in buttons
                DllCall("RedrawWindow", "Ptr", hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x101)
    }


    static SideItem(id, glyph, label, y) {
        c := this.g.Add("Text", Format("x10 y{} w176 h{} +0xE +0x100", y, this.SIDE_ITEM_H), "")
        it := {c: c, id: id, glyph: glyph, label: label, hot: false, y: y}
        Hover.Add(c, (hot) => Settings.SideDraw(it, hot))
        this.WatchChoice(c, (*) => Settings.Go(id))
        this.items.Push(it)
    }

    static RevealReports(reveal) {
        if this.sideReveal = reveal
            return
        this.sideReveal := reveal
        this.SideRefresh()
    }

    static SideFrame(y) {
        previous := this.sideY
        this.sideY := y
        ; Each row clips the moving highlight to its own bitmap.
        for it in this.items
            if Abs(previous - it.y) < this.SIDE_ITEM_H || Abs(y - it.y) < this.SIDE_ITEM_H
                this.SideDraw(it)
        for gap in this.sideGaps
            if (previous < gap.bottom && previous + this.SIDE_ITEM_H > gap.y)
                || (y < gap.bottom && y + this.SIDE_ITEM_H > gap.y)
                this.DrawSideGap(gap)
    }

    static DrawSideGap(gap := 0) {
        if !gap {
            for item in this.sideGaps
                this.DrawSideGap(item)
            return
        }
        dy := this.sideY - gap.y
        Gfx.SetImage(gap.c, Gfx.Render(176, gap.bottom - gap.y,
            cx => Settings.PaintGap(cx, dy), Th.c.side))
    }

    static PaintGap(cx, dy) {
        top := dy*cx.s, height := Gfx.Px(this.SIDE_ITEM_H)
        if top >= cx.h || top + height <= 0
            Gfx.Rect(cx.gr, 10*cx.s, cx.h/2, cx.w-20*cx.s, 1, Th.c.line)
        else
            Gfx.FillRR(cx.gr, 0, top, cx.w, height, 9*cx.s, Th.c.sel)
    }

    static SideDraw(it, hot := "") {
        if hot != ""
            it.hot := hot ? true : false
        it.c.GetPos(, , &pw, &ph)
        active := it.id = this.cur
        bitmap := Gfx.SideBitmap(pw, ph, it.glyph, it.label, active, it.hot, this.sideY - it.y)
        if hot = "" || Motion.jobs.Has("sideSelection") {
            Motion.Stop(it.c.Hwnd, true)
            Gfx.SetImage(it.c, bitmap)
        } else
            Motion.Bitmap(it.c, bitmap, "SideHover")
    }

    static SideRefresh() {
        if !this.sideCard
            return
        this.sideCard.GetPos(, , &pw, &ph)
        Gfx.SetImage(this.sideCard, Gfx.SideCardBitmap(pw, ph, Cfg.Day, Cfg.TodayGoal(), LatinKey.Pretty(Cfg.MenuKey), this.sideFill))
    }

    static BeginPage(id) {
        this.pg := []
        this.pages[id] := this.pg
    }

    static PageHead(title, sub, tw := 420, sw := 520, guide := 0) {
        if guide {
            UI.Font_(this.g, "s17 bold", Th.s.hi)
            t := this.g.AddText("x" this.X0 " y66 h30 +0x200 Background" Th.s.bg, title)
            Winter.AddLabel(t, Th.c.hi & 0xFFFFFF)
            t.GetPos(, , &width)
            this.pg.Push(UI.Btn(this.g, this.X0 + width + 8, 68, 26, 26, "?", guide, "guide"))
        } else
            t := UI.Label(this.g, this.X0, 66, tw, 30, title, Th.s.hi, "s17 bold")
        if sub = "" && (!guide || sw = 0) {
            this.pg.Push(t)
            return 0
        }
        s := UI.Label(this.g, this.X0, 96, sw, 22, sub, UI.DIM, "s10 norm")
        this.pg.Push(t, s)
        return s
    }

    static Cd(x, y, w, h, title := "", right := "") {
        c := UI.Card(this.g, x, y, w, h, title, right)
        this.pg.Push(c)
        return c
    }

    static Lbl(x, y, w, h, text, color := Th.s.txt2, opts := "s11 norm", bg := Th.s.card) {
        c := UI.Label(this.g, x, y, w, h, text, color, opts, bg)
        this.pg.Push(c)
        return c
    }

    static Cap(x, y, w, h, text) => this.Lbl(x, y, w, h, text, Th.s.dim, "s10 norm")

    static Edt(name, x, y, w, h, val, num := false) {
        e := UI.Input(this.g, x, y, w, h, val, "", false, Th.c.card)
        e.edit.OnEvent("Change", (ctrl, *) => Settings.SaveField(name, ctrl))
        if num
            e.edit.OnEvent("LoseFocus", (ctrl, *) => Settings.SaveField(name, ctrl, true))
        this.f[name] := e.edit
        this.pg.Push(e.frame, e.edit)
        return e.edit
    }

    static ConfigKey(name) {
        switch name {
            case "menukey": return Cfg.MenuKey
            case "scannerKey": return Cfg.ScannerKey
            case "reportKey": return Cfg.ReportKey
            case "clickerKey": return Cfg.ClickerKey
            default: return Cfg.Keys.Get(Integer(SubStr(name, 2)), "")
        }
    }

    static KeyF(name, x, y, w, h, cb) {
        c := UI.KeyField(this.g, x, y, w, h, this.ConfigKey(name), Th.c.card, true, cb)
        this.f[name] := c
        this.pg.Push(c)
        return c
    }

    static KeyRow(id, lx, lw, kx, y) {
        this.Lbl(lx, y, lw, 28, this.keyNames["k" id])
        this.KeyF("k" id, kx, y, 150, 28, (c) => Settings.SaveKey(id, c))
    }

    static BuildSection(id) {
        switch id {
            case "main":
                this.BuildMain()
                Winter.AddCards(this.mainRep)
            case "set":
                this.BuildSet()
                Winter.AddCards(this.lgCv)
            case "ev": this.BuildEv()
            case "iss": this.BuildIss()
            case "clicker": this.BuildClicker()
            case "scanner": this.BuildScanner()
            case "trig":
                TrgPage.Build()
                Winter.AddCards(TrgPage.hd, TrgPage.hd2, TrgPage.cv)
            case "binds":
                this.BuildBinds()
                Winter.AddCards(MyBinds.cv)
            case "cheat":
                this.BuildCheat()
                Winter.AddCards(this.hsHead, this.hsSub, this.gridc, this.hs, this.hsDet)
            case "themes": ThemePage.Build()
            case "pgo":
                PgoPage.Build()
                Winter.AddCards(PgoPage.cv)
        }
    }

    static Build(x := "", y := "", page := "main", quiet := false) {
        g := Gui("-Caption +Border +0x2000000" (quiet ? " +E0x80000" : ""))
        g.BackColor := UI.BG
        g.MarginX := 0, g.MarginY := 0
        this.g := g
        this.reportKey := ""
        W := this.W, H := this.H, SIDE := this.SIDE, HEADH := this.HEADH
        Winter.ClearImages()
        Winter.garlandCache := 0
        Winter.cards := [], Winter.labels := [], Winter.surfaces := Map(), Winter.lastFrame := 0
        Winter.Load()

        ; ApplyZ sends backs to HWND_BOTTOM in reverse order. Register snow first.
        this.snowBg := g.Add("Text", Format("x0 y{} w{} h{} +0xE +Disabled", HEADH, W, H - HEADH))
        UI.ToBack(this.snowBg)
        head := g.Add("Text", Format("x0 y0 w{} h{} +0xE +0x100", W, HEADH), "")
        head.GetPos(, , &hw, &hh)
        Gfx.SetImage(head, Gfx.HeadBitmap(hw, hh))
        minFn := (*) => g.Minimize()
        clsFn := (*) => ExitApp()
        bMin := UI.Btn(g, 770, 6, 40, HEADH - 7, "", minFn, "min", Th.c.bar)
        bCls := UI.Btn(g, 810, 6, 36, HEADH - 7, "", clsFn, "close", Th.c.bar)
        UI.Drag(head, g, [[bMin, minFn], [bCls, clsFn]])

        cardY := 500, rowStep := this.SIDE_ITEM_H
        y := HEADH + 14
        this.sideGaps := []
        for d in this.defs {
            if d[1] = "iss" || d[1] = "themes" {
                gapY := this.items[-1].y + this.SIDE_ITEM_H
                y += 16
                ; Continue the highlight across the non-clickable space between groups.
                gap := g.Add("Text", Format("x10 y{} w176 h{} +0xE +Disabled", gapY, y - gapY))
                this.sideGap := {c: gap, y: gapY, bottom: y}
                this.sideGaps.Push(this.sideGap)
                Winter.AddCards(gap)
            }
            this.SideItem(d[1], SideIcon(d[1], d[2]), d[3], y)
            y += rowStep
        }
        if !Th.busy
            this.sideFill := 0
        this.sideCard := g.Add("Text", "x10 y" cardY " w176 h96 +0xE")
        this.SideRefresh()

        fbl := g.Add("Text", Format("x{} y{} w{} h1 Background" Th.s.line0, SIDE, H - this.STRIP, W - SIDE))
        this.footerLine := fbl
        this.chrome := [head, bMin, bCls]
        for c in [head, fbl]
            UI.ToBack(c)

        Winter.AddCards(this.sideCard)
        ; Preserve previously opened pages on a theme change.
        for def in this.defs {
            id := def[1]
            if id = "main" || id = page || this.pages.Get(id, 0) {
                this.BuildSection(id)
                if id != page
                    for c in this.pages[id]
                        c.Visible := false
            } else
                this.pages[id] := 0
        }
        for item in this.items
            Winter.AddCards(item.c)
        UI.ApplyZ(g)

        this.Go(page, true)
        UI.Frame(g)
        g.OnEvent("Close", (*) => ExitApp())
        if quiet
            UI.Alpha(g, 0)
        g.Show((quiet ? "NoActivate " : "") "w" W " h" H (x = "" ? "" : " x" x " y" y))
        g.OnEvent("Size", ObjBindMethod(Settings, "OnSize"))
    }

    static SnapForm() {
        snap := Map()
        for name, c in this.f {
            if name = "q"
                continue
            try {
                h := c.Hwnd
                if UI.TogVals.Has(h)
                    snap[name] := ["t", UI.TogGet(c)]
                else if UI.KeyVals.Has(h)
                    snap[name] := ["k", UI.KeyGet(c)]
                else if UI.SegVals.Has(h)
                    snap[name] := ["s", UI.SegGet(c)]
                else if c.Type = "Edit"
                    snap[name] := ["e", c.Value]
            }
        }
        return snap
    }

    static RestoreForm(snap) {
        for name, v in snap {
            if !this.f.Has(name)
                continue
            c := this.f[name]
            try {
                switch v[1] {
                case "t":
                    UI.TogSet(c, v[2])
                case "k":
                    UI.KeySet(c, v[2])
                case "s":
                    UI.SegSet(c, v[2])
                case "e":
                    if c.Value != v[2]
                        c.Value := v[2]
                }
            }
        }
    }

    static CanPaint() => this.g && DllCall("IsWindowVisible", "Ptr", this.g.Hwnd)
        && !DllCall("IsIconic", "Ptr", this.g.Hwnd)

    static ResumeTimers() {
        if !this.CanPaint()
            return
        if this.cur = "pgo" {
            PgoPage.Draw()
            PgoDlg.DrawPhotos()
        }
        if !Th.busy && !Hover.users.Has(this.g.Hwnd) {
            this.SideRefresh()
            this.MainRefresh(this.reportKey = "")
        }
        Winter.Start()
        Hover.Start(this.g)
    }

    static OnSize(g, state, *) {
        if g != this.g
            return
        if state = -1
            this.Freeze()
        else if !Th.busy && !Hover.users.Has(g.Hwnd)
            this.ResumeTimers()
    }

    static Freeze() {
        Motion.Stop("sideSelection")
        Motion.Stop("sideReports")
        MyBinds.StopCapture()
        g := this.g
        if !g
            return
        for hwnd, ctrl in g
            Motion.Stop(hwnd)
        SetTimer(Winter.timer, 0)
        Winter.ClearImages()
        PgoPage.Pause()
        try Hover.Stop(g)
    }

    static ReskinPrep(page := "") {
        old := this.g
        if !old
            return 0
        vis := DllCall("user32\IsWindowVisible", "Ptr", old.Hwnd) ? true : false
        if page = ""
            page := this.cur
        snap := this.SnapForm()
        rc := Buffer(16, 0)
        DllCall("user32\GetWindowRect", "Ptr", old.Hwnd, "Ptr", rc)
        ox := NumGet(rc, 0, "Int"), oy := NumGet(rc, 4, "Int")
        if DllCall("IsIconic", "Ptr", old.Hwnd) || ox < -10000 || oy < -10000 {
            wp := Buffer(44, 0)
            NumPut("UInt", 44, wp, 0)
            DllCall("user32\GetWindowPlacement", "Ptr", old.Hwnd, "Ptr", wp)
            ox := NumGet(wp, 28, "Int"), oy := NumGet(wp, 32, "Int")
        }
        ToolTip()
        Hover.RemoveGui(old)
        PickList.Reg := Map()
        this.items := []
        this.f := Map()
        this.Build(ox, oy, page, true)
        ng := this.g
        DllCall("user32\SetWindowPos", "Ptr", ng.Hwnd, "Ptr", 0, "Int", ox, "Int", oy, "Int", 0, "Int", 0, "UInt", 0x15)
        this.RestoreForm(snap)
        this.SideRefresh()
        if !vis
            ng.Hide()
        DllCall("user32\RedrawWindow", "Ptr", ng.Hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x185)
        return {old: old, ng: ng, vis: vis}
    }

    static ReskinDone(o) {
        if !o
            return
        ng := o.ng
        UI.Alpha(ng, 255)
        ng.Opt("-E0x80000")
        UI.Forget(o.old)
        try o.old.Destroy()
        if o.vis && this.CanPaint() {
            this.ResumeTimers()
            try WinActivate("ahk_id " ng.Hwnd)
        }
    }

    static MainGuide() {
        hints := Map(
            "main", "Проверьте норму репортов за день и неделю, назначьте клавиши или обновите биндер.",
            "binds", "Назначьте клавиши для команд и макросов. Макрос запускает несколько действий одной клавишей.",
            "cheat", "Найдите ответ или команду по тексту.",
            "trig", "Задайте сокращения для ответов и выберите, какие отправлять сразу.",
            "iss", "Составьте список команд, задайте паузу между ними и клавишу запуска.",
            "ev", "Настройте серии телепортаций, ID семьи, дименшен и фам-таймеры.",
            "clicker", "Обычный кликер повторяет клики по таймеру.`nКликер репортов берёт свободный репорт и через 8 секунд продолжает поиск. Отвечаете вы.",
            "scanner", "Распознайте ID на экране и скопируйте их сразу или из истории.",
            "pgo", "Найдите вещь и сравните расцветки.",
            "themes", "Выберите тему, измените значки меню и скорость анимаций.",
            "set", "Задайте нормы репортов, настройте счётчик и команды при входе.")
        rows := []
        for page in this.defs
            rows.Push([page[3], hints[page[1]]])
        TrgPrompt.Open("Разделы биндера", rows, "Понятно", "main", 0)
    }

    static BuildMain() {
        this.BeginPage("main")
        g := this.g
        this.PageHead("Главная", "", 420, 0, () => Settings.MainGuide())
        this.pg.Push(UI.Btn(g, 684, 60, 152, 40, "Обновить", () => Updater.Check(), "ioLarge", Th.c.bg, "reload"))
        this.mainRep := g.Add("Text", "x220 y116 w616 h200 +0xE +0x100", "")
        Hover.Group(this.mainRep, () => Settings.DayAtCursor(), () => Settings.DayHover())
        this.WatchChoice(this.mainRep, (*) => Settings.MainClick())
        UI.ToBack(this.mainRep)
        this.pg.Push(this.mainRep)
        this.pg.Push(UI.Btn(g, 408, 231, 64, 42, "−1", () => Counter.Add(-1), "nb", Th.c.card))
        this.pg.Push(UI.Btn(g, 480, 231, 64, 42, "+1", () => Counter.Add(1), "ab", Th.c.card))

        this.Lbl(220, 334, 400, 30, "Горячие клавиши", Th.s.hi, "s13 bold", Th.s.bg)
        kc := g.Add("Text", "x220 y376 w616 h200 +0xE", "")
        UI.ToBack(kc)
        Winter.AddCards(kc)
        this.pg.Push(kc)
        kc.GetPos(, , &kw, &kh)
        Gfx.SetImage(kc, Gfx.MainKeysBitmap(kw, kh))
        cb := (c) => Settings.ApplyMainKeys()
        for i, name in ["menukey", "k1", "k2", "k3"]
            this.KeyF(name, 616, 376 + (i-1)*this.KEY_ROW + 9, 200, 32, cb)
        if Th.busy
            this.MainRefresh()
        else {
            this.reportFill := [0,0,0,0,0,0,0,0]
            this.DrawReport()
        }
    }

    static sideReveal := 0, sideFill := 0, reportFill := [0,0,0,0,0,0,0,0], reportKey := ""

    static MainRefresh(replay := false) {
        if !this.mainRep
            return
        goal := Cfg.TodayGoal()
        target := [goal > 0 ? Max(0, Min(1, Cfg.Day / goal)) : 0]
        peak := Max(10, Cfg.Days*)
        key := Cfg.Day "|" goal
        for n in Cfg.Days {
            target.Push(n / peak)
            key .= "|" n
        }
        changed := key != this.reportKey
        this.reportKey := key
        visible := this.CanPaint() && !Th.busy
        dur := visible ? Motion.Duration("Reports", replay ? 380 : 220) : 0
        if changed || (replay && this.sideFill != target[1])
            this.FillTo(this.sideCard, [this.sideFill], [target[1]], this.cur = "main" ? 0 : dur)
        if !replay && !changed {
            ; A hidden window or tab can interrupt a fill. Resume at the actual count.
            if !Motion.jobs.Has(this.mainRep.Hwnd)
                this.reportFill := target
            if !Motion.jobs.Has(this.sideCard.Hwnd) && this.sideFill != target[1]
                this.PaintFill(true, [target[1]])
            this.DrawReport()
            return
        }
        if replay
            this.reportFill := [0,0,0,0,0,0,0,0]
        this.FillTo(this.mainRep, this.reportFill, target, this.cur = "main" ? dur : 0)
    }

    static FillTo(ctrl, current, target, dur) {
        h := ctrl.Hwnd
        job := Motion.jobs.Get(h, 0)
        slopes := []
        moving := false
        for i, v in target {
            delta := v - current[i]
            moving := moving || delta != 0
            ; Carry the current velocity into a monotone cubic curve.
            slope := job && job.HasProp("velocity") ? job.velocity[i]*dur : 0
            slopes.Push(delta > 0 ? Min(3*delta, Max(0, slope)) : Max(3*delta, Min(0, slope)))
        }
        frame := {origin: current, target: target, slopes: slopes, ms: dur, start: A_TickCount,
            velocity: slopes.Clone(), side: ctrl = this.sideCard, done: 0, progress: 0}
        frame.draw := p => Settings.FillFrame(h, p)
        if !dur || !moving {
            Motion.Stop(h)
            this.PaintFill(frame.side, target)
            return
        }
        ; Replacing the curve must not restart the shared timer between clicks.
        for i, slope in slopes
            frame.velocity[i] := slope/dur
        Motion.Register(h, frame)
        this.PaintFill(frame.side, current)
    }

    static FillFrame(h, p) {
        frame := Motion.jobs[h]
        t := p = 1 ? 1 : Min(1, (A_TickCount-frame.start)/frame.ms)
        values := []
        for i, v in frame.target {
            delta := v-frame.origin[i], slope := frame.slopes[i]
            values.Push(t = 1 ? v : frame.origin[i] + delta*t*t*(3-2*t) + slope*t*(1-t)**2)
            frame.velocity[i] := (6*delta*t*(1-t) + slope*(1-t)*(1-3*t))/frame.ms
        }
        this.PaintFill(frame.side, values)
    }

    static PaintFill(side, values) {
        if side {
            this.sideFill := values[1]
            this.SideRefresh()
        } else {
            this.reportFill := values
            this.DrawReport()
        }
    }

    static DrawReport() {
        this.mainRep.GetPos(, , &w, &h)
        st := {rects: [], fill: this.reportFill}
        Gfx.SetImage(this.mainRep, Gfx.MainRepBitmap(w, h, Cfg.Day, Cfg.TodayGoal(), Cfg.Week, Cfg.WeekGoal(), Cfg.Days, Cfg.WD(), this.hoverDay ? this.hoverDay : this.selDay, st))
        this.barRects := st.rects
    }

    static DayAtCursor() {
        p := UI.CursorIn(this.mainRep)
        s := A_ScreenDPI / 96
        if p[2] >= 60 * s
            for i, r in this.barRects
                if p[1] >= r[1] - 4 * s && p[1] < r[1] + r[2] + 4 * s
                    return i
        return 0
    }

    static DayHover() {
        this.hoverDay := Hover.Index(this.mainRep)
        this.DrawReport()
    }

    static MainClick() {
        i := this.DayAtCursor()
        this.selDay := this.selDay = i ? 0 : i
        this.DrawReport()
    }

    static ApplyMainKeys() {
        f := this.f
        mk := UI.KeyGet(f["menukey"])
        if mk = "" {
            mk := "Insert"
            UI.KeySet(f["menukey"], mk)
        }
        keys := [UI.KeyGet(f["k1"]), UI.KeyGet(f["k2"]), UI.KeyGet(f["k3"])]
        if !SaveSettings(path => this.WriteMainKeys(path, mk, keys), "горячие клавиши") {
            UI.KeySet(f["menukey"], Cfg.MenuKey)
            loop 3
                UI.KeySet(f["k" A_Index], Cfg.Keys.Get(A_Index, ""))
            return
        }
        Cfg.MenuKey := mk
        for i, key in keys
            Cfg.Keys[i] := key
        Binds.Apply()
        this.SideRefresh()
        Toast("Клавиша сохранена")
    }

    static WriteMainKeys(path, mk, keys) {
        IniWrite(mk, path, "App", "MenuKey")
        for i, key in keys
            IniWrite(key, path, "Binds", "KEY" i)
    }

    static BuildSet() {
        this.BeginPage("set")
        g := this.g
        this.PageHead("Настройки", "")

        this.Cd(220, 112, 304, 208, "Персонаж и игра")
        for i, label in ["Пол", "Время /settimelocal", "Номер фракции", "Текстовые триггеры"]
            this.Lbl(236, 148 + (i-1)*40, 128, 32, label, Th.s.txt2, "s10 norm")
        gender := UI.Seg(g, 364, 148, 144, 32, ["Мужской", "Женский"], Cfg.Gender, Th.c.card)
        this.f["gender"] := gender
        this.WatchChoice(gender, (*) => Settings.SaveGender())
        this.pg.Push(gender)
        this.Edt("settime", 364, 189, 144, 30, Cfg.SetTime)
        this.Edt("fraction", 364, 229, 144, 30, Cfg.Fraction, true)
        scope := UI.Seg(g, 364, 268, 144, 32, ["GTA V", "Все окна"], Cfg.AllWindows ? 2 : 1, Th.c.card)
        this.pg.Push(scope)
        this.f["triggerScope"] := scope
        this.WatchChoice(scope, (*) => Settings.SaveTriggerScope())

        this.Cd(540, 112, 296, 208, "Счётчик репортов")
        for i, label in ["Нормы и счётчик", "На экране", "Положение", "Прозрачность"]
            this.Lbl(556, 148 + (i-1)*40, 148, 32, label, Th.s.txt2, "s10 norm")
        this.pg.Push(UI.Btn(g, 712, 149, 108, 30, "Настроить", () => CounterDlg.Open(), "g", Th.c.card))
        this.overlayVisibilityBtn := UI.Btn(g, 712, 189, 108, 30, Overlay.shown ? "Скрыть" : "Показать", () => Overlay.Toggle(), Overlay.shown ? "g" : "p", Th.c.card)
        this.overlayMoveBtn := UI.Btn(g, 712, 229, 108, 30, "Переместить", () => Overlay.BeginMove(), "g", Th.c.card)
        this.pg.Push(this.overlayMoveBtn, this.overlayVisibilityBtn)
        this.pg.Push(UI.Btn(g, 712, 269, 30, 30, "−", () => Overlay.AdjustOpacity(-5), "g", Th.c.card))
        UI.Font_(g, "s10 bold", Th.s.txt)
        this.overlayOpacityText := g.Add("Text", "x742 y269 w48 h30 Center +0x200 Background" Th.s.card, Cfg.OverlayOpacity "%")
        this.pg.Push(this.overlayOpacityText)
        this.pg.Push(UI.Btn(g, 790, 269, 30, 30, "+", () => Overlay.AdjustOpacity(5), "g", Th.c.card))

        this.Cd(220, 336, 224, 220, "Discord")
        for i, field in [["dis", "Мой", Cfg.Dis], ["gadis", "ГА", Cfg.DisGA], ["zgadis", "зГА", Cfg.DisZGA], ["chdis", "ЧХ", Cfg.DisCH]] {
            y := 376 + (i-1)*42
            this.Lbl(236, y, 44, 30, field[2], Th.s.txt2, "s10 norm")
            this.Edt(field[1], 284, y, 144, 30, field[3])
        }
        for n in ["dis", "gadis", "zgadis", "chdis"]
            SendMessage(0x1501, 1, StrPtr(n = "dis" ? "Имя в Discord" : "Не указан"), this.f[n])

        this.loginCard := this.Cd(460, 336, 376, 220, "Команды при входе")
        lgc := g.Add("Text", "x476 y368 w344 h138 +0xE +0x100", "")
        this.WatchChoice(lgc, (*) => Settings.LgClick())
        Hover.Add(lgc, (hot) => Settings.LgHover(hot), true)
        this.lgCv := lgc
        this.lgOff := 0
        this.lgHot := 0
        this.pg.Push(lgc)
        this.pg.Push(UI.Btn(g, 476, 510, 104, 30, "Включить все", () => Settings.LoginAll(1), "g", Th.c.card))
        this.pg.Push(UI.Btn(g, 588, 510, 116, 30, "Выключить все", () => Settings.LoginAll(0), "g", Th.c.card))
        this.pg.Push(UI.Btn(g, 712, 510, 108, 30, "Изменить", () => LoginDlg.Open(), "g", Th.c.card, "pencil"))
        this.LgReload()
    }

    static LgReload() {
        this.lgOn := Map()
        for d in Cfg.LoginDefs
            this.lgOn[d[2]] := Cfg.Login[d[2]] ? 1 : 0
        for c in Cfg.LoginCustom
            this.lgOn[c.id] := c.on ? 1 : 0
        this.LgRefresh()
    }

    static LgRefresh() {
        if !this.lgCv
            return
        this.lgItems := Cfg.LoginRows()
        this.LgDraw()
        this.LoginCount()
    }

    static LgCommit() {
        for d in Cfg.LoginDefs
            Cfg.Login[d[2]] := this.lgOn.Get(d[2], 0)
        for c in Cfg.LoginCustom
            c.on := this.lgOn.Get(c.id, 0) ? true : false
        if !SaveSettings(path => Cfg.WriteLogin(path), "команды входа") {
            Cfg.LoginLoad()
            return this.LgReload()
        }
        this.LgDraw()
        this.LoginCount()
    }

    static LgDraw() {
        if !this.lgCv
            return
        this.lgCv.GetPos(, , &pw, &ph)
        st := {items: this.lgItems, on: this.lgOn, off: this.lgOff, hot: this.lgHot}
        hb := Gfx.LoginChipsBitmap(pw, ph, st)
        this.lgOff := st.off
        this.lgSt := st
        Gfx.SetImage(this.lgCv, hb)
    }

    static LgAt() {
        st := this.lgSt
        if !st
            return 0
        p := UI.CursorIn(this.lgCv)
        for i, r in st.rects {
            if p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return i
        }
        return 0
    }

    static LgHover(hot) {
        if hot
            this.LgTick()
        else {
            this.lgHot := 0
            ToolTip()
            this.LgDraw()
        }
    }

    static LgTick() {
        i := this.LgAt()
        if i = this.lgHot
            return
        this.lgHot := i
        if i && this.lgSt.cut.Has(i) && this.lgSt.cut[i]
            ToolTip(this.lgItems[i].cmd)
        else
            ToolTip()
        this.LgDraw()
    }

    static LgClick() {
        i := this.LgAt()
        if !i
            return
        id := this.lgItems[i].id
        this.lgOn[id] := this.lgOn.Get(id, 0) ? 0 : 1
        this.LgCommit()
    }

    static LgWheel(steps) {
        MouseGetPos(, , , &ctl, 2)
        if ctl != this.lgCv.Hwnd
            return
        if UI.ScrollBy(this, "lgOff", steps, 46, this.lgSt.maxOff)
            this.LgDraw()
        return 0
    }

    static LoginCount() {
        if !this.loginCard
            return
        n := 0
        for it in this.lgItems
            n += this.lgOn.Get(it.id, 0) ? 1 : 0
        UI.CardRight(this.loginCard, "Включено " n " из " this.lgItems.Length)
    }

    static LoginAll(v) {
        for it in this.lgItems
            this.lgOn[it.id] := v ? 1 : 0
        this.LgCommit()
    }

    static BindsGuide() {
        msg := "Команды"
            . "`n1. Нажмите на поле справа от действия и нажмите нужную клавишу, сочетание или боковую кнопку мыши. Чтобы снять назначение, нажмите в этом поле Delete или Backspace."
            . "`n2. Для своей команды выберите «Изменить» → «Новый». Введите название действия и команду чата."
            . "`n3. Выберите «Отправить сразу» или «Оставить в чате», если хотите дописать текст перед отправкой. Нажмите «Сохранить» и назначьте клавишу в списке команд."
            . "`n`nМакросы"
            . "`n1. Нажмите «Новый макрос», укажите название и назначьте клавишу запуска."
            . "`n2. Чтобы добавить действие, нажмите «Шаг». Например, выберите «Открыть чат (T)», затем «Текст + Enter». Стрелками меняйте порядок шагов."
            . "`n3. Кнопка «Проверить» запускает макрос через 3 секунды. За это время переключитесь в игру. Макрос выполнит действия и может отправить текст в чат."
        TrgPrompt.Open("Как настроить бинды", StrSplit(msg, "`n`n"), "Понятно", "keys", 0)
    }

    static BuildBinds() {
        this.BeginPage("binds")
        this.grpCmd := [], this.grpMy := []
        this.bindSub := this.PageHead("Бинды", "", 300, 380, () => Settings.BindsGuide())
        seg := UI.Seg(this.g, 606, 70, 230, 28, ["Команды", "Макросы"], this.bindTab, Th.c.bg)
        this.WatchChoice(seg, (*) => Settings.BindTabClick(seg))
        this.pg.Push(seg)
        this.grpCmd.Push(this.Cd(220, 130, 616, 399, "Действия"))
        this.bindRows := []
        loop 14 {
            slot := A_Index
            col := Floor((slot - 1) / 7)
            x := 236 + col * 302
            y := 166 + Mod(slot - 1, 7) * 44
            label := this.Lbl(x, y, 140, 28, "")
            key := UI.KeyField(this.g, x + 142, y, 140, 28, "", Th.c.card, true
                , Settings.BindKeyChanged.Bind(Settings, slot))
            this.pg.Push(key)
            this.bindRows.Push({label: label, key: key})
        }
        this.bindBar := this.g.Add("Text", "x829 y166 w7 h292 +0xE +0x100", "")
        this.pg.Push(this.bindBar)
        eb := UI.Btn(this.g, 236, 484, 150, 32, "Изменить", () => BindDlg.Open(), "g", Th.c.card, "pencil")
        this.pg.Push(eb)
        this.grpCmd.Push(eb)
        MyBinds.BuildUI()
    }

    static SwitchSubTab(apply, top, bottom, changed := 0) {
        previous := A_IsCritical
        Critical()
        try {
            h := this.g.Hwnd
            DllCall("SendMessageW", "Ptr", h, "UInt", 0xB, "Ptr", 0, "Ptr", 0)
            try apply.Call()
            finally DllCall("SendMessageW", "Ptr", h, "UInt", 0xB, "Ptr", 1, "Ptr", 0)
            rc := Buffer(16)
            NumPut("Int", Gfx.Px(this.SIDE), "Int", Gfx.Px(top), "Int", Gfx.Px(this.W), "Int", Gfx.Px(bottom), rc)
            Winter.UpdatePage(Map(), rc, changed)
            Hover.Queue()
        } finally Critical(previous)
    }

    static BindTabClick(seg) {
        v := UI.SegGet(seg)
        if v = this.bindTab && !MyBinds.sel
            return
        MyBinds.StopCapture()
        MyBinds.sel := 0
        this.bindTab := v
        this.SwitchSubTab(() => Settings.BindTabApply(), 98, this.H - this.STRIP)
    }

    static BindTabApply(reveal := 0) {
        on := this.cur = "binds"
        if this.bindTab = 2
            this.BindRefresh()
        else
            MyBinds.Refresh()
        for c in this.grpCmd
            c.Visible := on && this.bindTab = 1
        for c in this.grpMy
            c.Visible := on && this.bindTab = 2
        if this.bindSub
            this.bindSub.Text := this.bindTab = 1 ? "Команды чата по клавише или кнопке мыши" : "Свой текст или команды на любую клавишу"
        if this.bindTab = 1
            this.BindRefresh()
        else
            MyBinds.Refresh(reveal)
    }

    static BindRefresh() {
        if !this.bindBar
            return
        this.bindVisible := []
        for i, d in ChatBinds.items {
            if !d.hide
                this.bindVisible.Push(i)
        }
        this.bindOff := Min(this.bindOff, Max(0, this.bindVisible.Length - this.bindRows.Length))
        for slot, row in this.bindRows {
            pos := this.bindOff + slot
            shown := this.cur = "binds" && this.bindTab = 1 && this.bindVisible.Has(pos)
            row.label.Visible := shown
            row.key.Visible := shown
            if shown {
                i := this.bindVisible[pos]
                d := ChatBinds.items[i]
                row.label.Text := d.name
                UI.KeySet(row.key, d.key)
            }
        }
        this.bindBar.Visible := this.cur = "binds" && this.bindTab = 1 && this.bindVisible.Length > this.bindRows.Length
        if this.bindBar.Visible {
            this.bindBar.GetPos(, , &w, &h)
            Gfx.SetImage(this.bindBar, Gfx.BindBarBitmap(w, h, this.bindVisible.Length, this.bindRows.Length, this.bindOff))
        }
    }

    static BindScroll(dir) {
        if (this.bindVisible.Length - this.bindRows.Length) <= 0
            return
        this.bindOff := Max(0, Min(Max(0, this.bindVisible.Length - this.bindRows.Length), this.bindOff + dir))
        this.BindRefresh()
    }

    static BindBarDrag() {
        maxOff := this.bindVisible.Length - this.bindRows.Length
        if maxOff <= 0 || !this.bindBar.Visible
            return
        ControlGetPos(, , , &h, this.bindBar.Hwnd)
        thumb := Max(24 * A_ScreenDPI / 96, h * this.bindRows.Length / this.bindVisible.Length)
        loop {
            p := UI.CursorIn(this.bindBar)
            this.bindOff := Round(Max(0, Min(1, (p[2] - thumb / 2) / (h - thumb))) * maxOff)
            this.BindRefresh()
            if !GetKeyState("LButton", "P")
                break
            Sleep(15)
        }
    }

    static BindKeyChanged(slot, *) {
        pos := this.bindOff + slot
        if !this.bindVisible.Has(pos)
            return
        i := this.bindVisible[pos]
        ChatBinds.items[i].key := UI.KeyGet(this.bindRows[slot].key)
        if !ChatBinds.Save()
            this.BindRefresh()
    }

    static BuildEv() {
        this.BeginPage("ev")
        this.PageHead("Ивенты", "ТП-серии и фам-таймеры")

        this.Cd(220, 130, 300, 180, "ТП-серии")
        loop 4
            this.KeyRow(3 + A_Index, 236, 110, 354, 165 + (A_Index - 1) * 34)

        this.Cd(536, 130, 300, 180, "Параметры")
        this.Lbl(552, 165, 130, 28, "Дименшен")
        this.Edt("dim", 710, 165, 110, 28, Cfg.Dimension, true)
        this.Lbl(552, 199, 130, 28, "ID фамы")
        this.Edt("fam", 710, 199, 110, 28, Cfg.Fam, true)
        z := UI.Seg(this.g, 552, 246, 268, 28, ["ВЗЗ · 100", "MCL · 150"], Cfg.ZoneMode = 2 ? 2 : 1, Th.c.card)
        this.f["zone"] := z
        this.WatchChoice(z, (*) => Settings.SaveZone())
        this.pg.Push(z)

        this.Cd(220, 326, 616, 199, "Фам-таймеры")
        loop 4
            this.KeyRow(9 + A_Index, 236, 120, 358, 363 + (A_Index - 1) * 34)
        loop 3
            this.KeyRow(13 + A_Index, 546, 120, 668, 363 + (A_Index - 1) * 34)
    }

    static BuildIss() {
        this.BeginPage("iss")
        this.PageHead("Выдача", "")

        this.Cd(220, 112, 616, 317, "Команды для выдачи")
        e := UI.Input(this.g, 236, 142, 584, 237, Cfg.CommandsText(), "Multi +VScroll +WantReturn", true, Th.c.card)
        UI.Dark(e.edit)
        this.f["cmds"] := e.edit
        this.pg.Push(e.frame, e.edit)
        this.cnt := this.Lbl(236, 390, 300, 28, "", Th.s.dim, "s10 norm")
        this.Lbl(550, 390, 80, 28, "Пауза")
        this.Edt("issueDelay", 638, 390, 110, 28, Cfg.IssueDelay, true)
        this.Lbl(756, 390, 40, 28, "мс")
        e.edit.OnEvent("Change", (*) => Settings.IssCount())
        this.IssCount()

        this.Cd(220, 445, 428, 87, "Запуск")
        this.Lbl(237, 479, 200, 28, "Клавиша выдачи")
        this.KeyF("k8", 484, 479, 150, 28, (c) => Settings.SaveKey(8, c))
        this.pg.Push(UI.Btn(this.g, 663, 445, 173, 34, "Сохранить команды"
            , () => Settings.SaveIss(), "p", Th.c.bg))
    }

    static SaveIss() {
        try Cfg.SaveCommands(this.f["cmds"].Value)
        catch as err
            return SaveError("команды", err)
        Toast("Команды сохранены")
    }

    static IssCount() {
        n := 0
        for ln in StrSplit(this.f["cmds"].Value, "`n", "`r") {
            if Trim(ln) != ""
                n++
        }
        this.cnt.Text := "Команд: " n
    }

    static ReadIssueDelay() => Cfg.ReadDelay(this.f["issueDelay"].Value, "Выдача")

    static ScannerGuide() {
        launch := Cfg.ScannerKey != "" ? "В GTA5 нажмите " LatinKey.Pretty(Cfg.ScannerKey) " или выберите «Открыть сканер» в настройках."
            : "Нажмите «Открыть сканер». Для запуска из GTA5 назначьте клавишу в поле «Выделение области»."
        msg := "1. " launch
            . "`n`n2. Зажмите левую кнопку мыши, обведите область с ID и отпустите кнопку. Если включена лупа, меняйте увеличение колёсиком."
            . "`n`n3. Нажмите на распознанный статик, чтобы скопировать его. Для нескольких статиков выделите их с зажатым Ctrl и нажмите Ctrl+C."
            . "`n`n4. Нажмите Esc, чтобы выйти. На вкладке «История» можно снова скопировать любой из 20 последних ID до выхода из биндера."
        TrgPrompt.Open("Как сканировать статики", msg, "Понятно", "search", 0)
    }

    static AutomationGuide() {
        report := Cfg.ReportKey = "" ? "назначенную клавишу" : LatinKey.Pretty(Cfg.ReportKey)
        key := Cfg.ClickerKey = "" ? "назначенную кнопку" : LatinKey.Pretty(Cfg.ClickerKey)
        msg := "Репорты в GTA5"
            . "`n1. Назначьте клавишу запуска, выберите скорость и разрешение. В режиме «Авто» биндер использует размер окна игры."
            . "`n2. Откройте список репортов и нажмите " report ". Кликер возьмёт свободный репорт и поставит курсор в поле ответа."
            . "`n3. Введите и отправьте ответ сами. Через 8 секунд поиск продолжится. Если нужно больше времени, нажмите ту же клавишу ещё раз, чтобы остановить поиск."
            . "`n`nОбычный кликер в GTA5"
            . "`n1. Нажмите на поле «Кнопка кликера» и выберите клавишу или кнопку мыши. Задайте интервал в миллисекундах и включите кликер. Индикатор счётчика загорится красным."
            . "`n2. Наведите курсор на цель. В режиме «Удержание» держите " key " для повторных кликов. В режиме «Нажатие» нажмите кнопку один раз для запуска и ещё раз для остановки."
        TrgPrompt.Open("Как пользоваться автоматизацией", StrSplit(msg, "`n`n"), "Понятно", "play", 0)
    }

    static TestNotice() {
        UI.Font_(this.g, "s10 norm", "FB923C")
        notice := this.g.AddText("x" this.X0 " y96 h22 +0x200 Background" Th.s.bg, "Тестовая функция.")
        Winter.AddLabel(notice, 0xFB923C)
        this.pg.Push(notice)
        notice.GetPos(, , &width)
        return width + 4
    }

    static BuildScanner() {
        this.BeginPage("scanner")
        this.scanSub := this.PageHead("Сканер статиков", "", 310, 610, () => Settings.ScannerGuide())
        this.scanTab := UI.Seg(this.g, 572, 59, 264, 36, ["История", "Настройки"], 2, Th.c.bg)
        this.pg.Push(this.scanTab)
        this.scanActive := 2
        this.WatchChoice(this.scanTab, (*) => Settings.ScannerTabClick())

        this.scanOptions := []
        this.pg := this.scanOptions
        this.Cd(220, 130, 616, 106, "Запуск")
        this.Lbl(240, 178, 200, 36, "Выделение области")
        this.KeyF("scannerKey", 448, 176, 176, 38, (*) => Settings.SaveScannerKey())
        this.pg.Push(UI.Btn(this.g, 636, 176, 180, 38, "Открыть сканер", () => StaticScanner.FromMenu(), "g", Th.c.card, "search"))
        this.Cd(220, 250, 616, 298, "Поведение")
        for i, label in ["Закрывать после копирования", "Копировать вместе с #",
            "Убирать повторяющиеся ID в списке", "Показывать лупу", "Показывать список результатов"] {
            bit := 1 << (i-1), y := 296 + (i-1)*49
            this.Lbl(240, y, 408, 36, label)
            c := UI.Seg(this.g, 660, y, 156, 36, ["Выкл", "Вкл"], Cfg.ScannerFlags & bit ? 2 : 1)
            this.WatchChoice(c, Settings.SaveScannerFlag.Bind(Settings, bit))
            this.pg.Push(c)
        }

        this.scanHistory := []
        this.pg := this.scanHistory
        this.scanCard := this.Cd(220, 130, 616, 418, "Последние статики")
        this.scanClear := UI.Btn(this.g, 654, 144, 162, 34, "Очистить историю", () => Settings.ClearScannerHistory(), "o", Th.c.card)
        this.pg.Push(this.scanClear)
        this.scanEmpty := UI.Label(this.g, 240, 323, 576, 32, "Здесь появятся скопированные статики.", Th.s.dim, "s11 norm", Th.s.card, false)
        this.scanEmpty.Opt("+Center")
        Winter.AddLabel(this.scanEmpty, Th.c.dim & 0xFFFFFF, true)
        this.pg.Push(this.scanEmpty)
        this.scanRows := []
        loop 20 {
            i := A_Index-1
            c := UI.Btn(this.g, 240+Mod(i,4)*146, 196+(i//4)*68, 138, 52, "", Settings.CopyScannerId.Bind(Settings, A_Index), "io", Th.c.card)
            this.scanRows.Push(c)
            this.pg.Push(c)
        }
        this.pg := this.pages["scanner"]
        this.pg.Push(this.scanOptions*)
        this.pg.Push(this.scanHistory*)
    }

    static SaveScannerFlag(bit, c, *) {
        flags := UI.SegGet(c) = 2 ? Cfg.ScannerFlags | bit : Cfg.ScannerFlags & ~bit
        if flags = Cfg.ScannerFlags
            return
        if SaveOption(flags, "Scanner", "Flags", "настройки сканера")
            Cfg.ScannerFlags := flags
        else
            UI.SegSet(c, Cfg.ScannerFlags & bit ? 2 : 1)
    }

    static ScannerTabClick() {
        if UI.SegGet(this.scanTab) != this.scanActive
            this.SwitchSubTab(() => Settings.ScannerTabApply(), 96, this.H - this.STRIP)
    }

    static ScannerTabApply() {
        this.scanActive := UI.SegGet(this.scanTab)
        history := this.scanActive = 1
        this.HideControls(history ? this.scanOptions : this.scanHistory)
        this.scanSub.Text := history ? "Нажмите на статик в истории, чтобы скопировать его."
            : "Сканер может ошибаться. Сверяйте статики перед копированием."
        if history {
            this.scanCard.Visible := true
            this.RefreshScannerHistory()
        } else {
            for c in this.scanOptions
                c.Visible := true
        }
    }

    static RefreshScannerHistory() {
        ids := StaticScanner.history
        this.scanClear.Visible := ids.Length > 0
        this.scanEmpty.Visible := !ids.Length
        for i, c in this.scanRows {
            if i <= ids.Length
                UI.BtnSet(c, "#" ids[i])
            c.Visible := i <= ids.Length
        }
    }

    static CopyScannerId(i) {
        id := StaticScanner.history[i]
        try A_Clipboard := (Cfg.ScannerFlags & 2 ? "#" : "") id
        catch {
            Toast("Буфер обмена занят")
            return
        }
        UI.BtnFlash(this.scanRows[i], "Скопировано", 850)
    }

    static ClearScannerHistory() {
        StaticScanner.history := []
        this.SwitchSubTab(() => Settings.RefreshScannerHistory(), 130, 548)
    }

    static SaveScannerKey() {
        field := this.f["scannerKey"]
        key := UI.KeyGet(field)
        if !SaveOption(key, "Scanner", "Key", "клавишу сканера") {
            UI.KeySet(field, Cfg.ScannerKey)
            return
        }
        Cfg.ScannerKey := key
        Binds.Apply()
    }

    static BuildClicker() {
        this.BeginPage("clicker")
        this.clickSub := this.PageHead("Автоматизация", "", 310, 610, () => Settings.AutomationGuide())
        this.clickTab := UI.Seg(this.g, 572, 59, 264, 36, ["Репорты", "Обычный"], 1, Th.c.bg)
        this.pg.Push(this.clickTab)
        this.WatchChoice(this.clickTab, (*) => Settings.SwitchSubTab(() => Settings.ClickerTabApply(), 96, Settings.H - Settings.STRIP))
        this.pg := this.normalControls := []
        this.Cd(220, 130, 616, 236, "Настройки кликера")

        this.Lbl(240, 172, 250, 32, "Кликер")
        enabled := UI.Seg(this.g, 572, 170, 244, 36, ["Выключен", "Включён"], Cfg.ClickerEnabled ? 2 : 1)
        this.f["clickerEnabled"] := enabled
        this.pg.Push(enabled)
        this.WatchChoice(enabled, (*) => Settings.SaveClickerEnabled())

        this.Lbl(240, 220, 250, 32, "Кнопка кликера")
        this.KeyF("clickerKey", 572, 218, 244, 36, (*) => Settings.SaveClickerKey())

        this.Lbl(240, 268, 250, 32, "Интервал между кликами")
        this.Edt("clickerInterval", 572, 266, 160, 36, Cfg.ClickerInterval, true)
        this.Lbl(744, 268, 50, 32, "мс")

        this.Lbl(240, 316, 250, 32, "Режим работы")
        mode := UI.Seg(this.g, 572, 314, 244, 36, ["Удержание", "Нажатие"], Cfg.ClickerMode = "toggle" ? 2 : 1)
        this.f["clickerMode"] := mode
        this.WatchChoice(mode, (*) => Settings.SaveMode())
        this.pg.Push(mode)

        this.pg := this.reportControls := []
        this.noticeWidth := this.TestNotice()
        this.Cd(220, 130, 616, 188, "Взятие репортов")
        this.Lbl(240, 172, 250, 32, "Запуск и остановка")
        this.KeyF("reportKey", 572, 170, 244, 36, (*) => Settings.SaveReport("Key"))
        this.Lbl(240, 220, 130, 32, "Скорость")
        this.Lbl(240, 268, 250, 32, "Разрешение игры")
        speed := UI.Seg(this.g, 376, 218, 440, 36, ["Обычный", "Быстрый", "Супер быстрый"], Cfg.ReportSpeed)
        this.f["reportSpeed"] := speed
        this.pg.Push(speed)
        this.WatchChoice(speed, (*) => Settings.SaveReport("Speed"))
        this.reportResBtn := UI.Btn(this.g, 572, 266, 244, 36, this.ResLabel(Cfg.ReportRes), () => Settings.ReportMenu(), "o", Th.c.card)
        this.pg.Push(this.reportResBtn)
        this.pg := this.pages["clicker"]
        this.pg.Push(this.normalControls*)
        this.pg.Push(this.reportControls*)
    }

    static ClickerTabApply() {
        reports := UI.SegGet(this.clickTab) = 1
        offset := reports ? this.noticeWidth : 0
        this.clickSub.Move(this.X0 + offset, , 610 - offset)
        this.clickSub.Text := reports ? "Перед ответом убедитесь, что кликер открыл нужный репорт." : "Повторные нажатия левой кнопкой мыши в GTA5"
        this.HideControls(reports ? this.normalControls : this.reportControls)
        for c in (reports ? this.reportControls : this.normalControls)
            c.Visible := true
    }

    static ResLabel(res) => res = "auto" ? "Авто по окну игры" : StrReplace(res, "x", " × ")

    static ReportMenu() {
        choices := Map("auto", true)
        loop MonitorGetCount() {
            MonitorGet(A_Index, &l, &t, &r, &b)
            choices[(r-l) "x" (b-t)] := true
        }
        for res in ["1920x1080", "2560x1440", "3840x2160", "1600x900", "1366x768", "1280x720", "1680x1050", "3440x1440", Cfg.ReportRes]
            choices[res] := true
        items := []
        for res in choices
            items.Push({tx: this.ResLabel(res), ic: "play", on: res = Cfg.ReportRes, fn: Settings.SaveReport.Bind(Settings, "Res", res)})
        CatMenu.Show(this.g, this.reportResBtn, items, 244)
    }

    static SaveReport(name, choice := "", *) {
        prop := "Report" name
        old := Cfg.%prop%
        if name = "Res"
            value := choice
        else {
            c := this.f["report" name]
            value := name = "Key" ? UI.KeyGet(c) : UI.SegGet(c)
        }
        if value = old
            return
        if SaveOption(value, "ReportClicker", name, "настройки репортов") {
            Cfg.%prop% := value
            if name = "Res"
                UI.BtnSet(this.reportResBtn, this.ResLabel(value))
            ReportClicker.Apply()
            return
        }
        if name = "Key"
            UI.KeySet(c, old)
        else if name != "Res"
            UI.SegSet(c, old)
    }

    static SaveClickerKey() {
        key := UI.KeyGet(this.f["clickerKey"])
        if key = "" && (Cfg.ClickerEnabled || UI.SegGet(this.f["clickerEnabled"]) = 2) {
            UI.KeySet(this.f["clickerKey"], Cfg.ClickerKey)
            Toast("Выберите кнопку кликера")
            return
        }
        if !SaveOption(key, "Clicker", "Key", "кнопку кликера") {
            UI.KeySet(this.f["clickerKey"], Cfg.ClickerKey)
            return
        }
        Cfg.ClickerKey := key
        Clicker.Apply()
        Toast("Кнопка кликера сохранена")
    }

    static SaveClickerEnabled() {
        enabled := UI.SegGet(this.f["clickerEnabled"]) = 2
        if enabled && UI.KeyGet(this.f["clickerKey"]) = "" {
            UI.SegSet(this.f["clickerEnabled"], Cfg.ClickerEnabled ? 2 : 1)
            Toast("Выберите кнопку кликера")
            return
        }
        if enabled && (owner := this.KeyOwner(Cfg.ClickerKey, this.f["clickerKey"])) {
            UI.SegSet(this.f["clickerEnabled"], 1)
            Toast("Клавиша уже назначена: " owner)
            return
        }
        if !SaveOption(enabled ? 1 : 0, "Clicker", "Enabled", "состояние кликера") {
            UI.SegSet(this.f["clickerEnabled"], Cfg.ClickerEnabled ? 2 : 1)
            return
        }
        Cfg.ClickerEnabled := enabled
        Clicker.Apply()
    }

    static KeyOwner(key, except := 0) {
        static fixed := Map("^f9", "Перезапуск скрипта", "^f10", "Выход из скрипта")
        if key = ""
            return ""
        if owner := fixed.Get(StrLower(key), "")
            return owner
        for name, label in this.keyNames {
            if except && (name = except || this.f.Get(name, 0) = except)
                continue
            if this.ConfigKey(name) = key
                return "«" label "»"
        }
        for list in [ChatBinds.items, MyBinds.items] {
            for i, item in list {
                if except && list = MyBinds.items && except = MyBinds.keyF && i = MyBinds.sel
                    continue
                if item.key = key
                    return "«" item.name "»"
            }
        }
        return ""
    }

    static BuildCheat() {
        this.BeginPage("cheat")
        g := this.g
        s := A_ScreenDPI / 96
        this.hsHead := g.Add("Text", "x220 y54 w440 h50 +0xE +0x100 +0x4000000", "")
        this.WatchChoice(this.hsHead, (*) => Settings.HsHeadClick())
        this.hsSub := g.Add("Text", "x220 y104 w616 h20 +0xE +0x4000000", "")
        this.pg.Push(this.hsHead, this.hsSub)
        this.hsHintTop := g.Add("Text", "x676 y74 w160 h28 +0xE", "")
        this.hsHintTop.GetPos(, , &hw, &hh)
        Gfx.SetImage(this.hsHintTop, Gfx.SearchHintBitmap(hw, hh))
        this.pg.Push(this.hsHintTop)

        this.HsSecsBuild()

        sf := g.Add("Text", "x220 y128 w616 h38 +0xE +0x100", "")
        this.sf := sf
        UI.ToBack(sf)
        this.WatchChoice(sf, (*) => Settings.SearchClick())
        UI.Font_(g, "s11 norm")
        q := g.Add("Edit", Format("x{} y128 w190 r1 Background{} c{} -E0x200 -Border", 220 + 44, UI.FIELD, Th.s.hi), "")
        ControlGetPos(, &fy, , &fh, sf.Hwnd)
        ControlGetPos(&ex, , &ew, , q.Hwnd)
        eh := UI.TextH(q) + 2
        DllCall("SetWindowPos", "Ptr", q.Hwnd, "Ptr", 0, "Int", ex, "Int", fy + (fh - eh) // 2, "Int", ew, "Int", eh, "UInt", 0x14)
        SendMessage(0x1501, 1, StrPtr("Поиск по триггеру и тексту…"), q)
        q.OnEvent("Change", (*) => Settings.Filter())
        q.OnEvent("Focus", (*) => (Settings.qFocus := true, Settings.SearchDraw()))
        q.OnEvent("LoseFocus", (*) => (Settings.qFocus := false, Settings.SearchDraw()))
        UI.ToFront(q)
        q.searchFrame := sf.Hwnd
        this.q := q
        this.f["q"] := q
        this.pg.Push(sf, q)

        gridc := g.Add("Text", Format("x220 y174 w{} h410 +0xE +0x100", 616 + Gfx.GridGutter), "")
        this.WatchChoice(gridc, (*) => Settings.GridClick())
        Hover.Add(gridc, (hot) => Settings.GridHover(hot), true)
        this.gridc := gridc
        this.pg.Push(gridc)

        chips := g.Add("Text", "x220 y180 w616 h26 +0xE +0x100", "")
        Hover.Group(chips, () => Hover.ChipAt(chips, Settings.hsChipRects), () => Settings.ChipsDraw())
        this.WatchChoice(chips, (*) => Settings.ChipClick())
        this.hsChips := chips
        this.pg.Push(chips)

        hs := g.Add("Text", "x220 y220 w316 h336 +0xE +0x100", "")
        hs.OnEvent("Click", (*) => Settings.HsClick())
        hs.OnEvent("DoubleClick", (*) => Settings.HsClick(true))
        Hover.Add(hs, (hot) => Settings.HsHover(hot), true)
        this.hs := hs
        this.pg.Push(hs)

        det := g.Add("Text", "x550 y220 w286 h336 +0xE", "")
        this.hsDet := det
        this.pg.Push(det)
        this.hsCopyBtn := UI.Btn(g, 568, 502, 142, 36, "Копировать триггер", () => Settings.CopyTrig(), "p", Th.c.card)
        this.hsFavBtn := UI.Btn(g, 718, 502, 100, 36, "Избранное", () => Settings.FavToggle(), "g", Th.c.card, "star")
        this.pg.Push(this.hsCopyBtn, this.hsFavBtn)

        hints := g.Add("Text", Format("x{} y{} w{} h{} +0xE", this.SIDE, this.H - this.STRIP + 1, this.W - this.SIDE, this.STRIP - 1), "")
        hints.GetPos(, , &hw, &hh)
        Gfx.SetImage(hints, Gfx.HintsBitmap(hw, hh))
        Winter.AddCards(hints)
        this.hsHints := hints
        this.pg.Push(hints)

        HotIf(HotCond("hsList", (*) => Settings.ListOK()))
        Hotkey("Up", (*) => Settings.MoveSel(-1), "On")
        Hotkey("Down", (*) => Settings.MoveSel(1), "On")
        Hotkey("Enter", (*) => Settings.CopyTrig(), "On")
        Hotkey("NumpadEnter", (*) => Settings.CopyTrig(), "On")
        Hotkey("Tab", (*) => Settings.CycleChip(1), "On")
        Hotkey("+Tab", (*) => Settings.CycleChip(-1), "On")
        Hotkey("Escape", (*) => Settings.HsBack(), "On")
        HotIf(HotCond("hsKeys", (*) => Settings.KeysOK()))
        Hotkey("^f", (*) => Settings.FocusSearch(), "On")
        HotIf(HotCond("hsBack", (*) => Settings.BackOK()))
        Hotkey("Backspace", (*) => Settings.HsBack(), "On")
        HotIf()
        this.Filter()
    }

    static HsSecsBuild() {
        have := Map()
        this.hsSecs := []
        for it in HS_LIST {
            if !have.Has(it.cat) {
                have[it.cat] := this.hsSecs.Length + 1
                this.hsSecs.Push([it.cat, 0])
            }
            this.hsSecs[have[it.cat]][2] += 1
        }
        this.hsSecs.Push(["Избранное", 0])
    }

    static HsRefresh() {
        if !this.gridc
            return
        this.HsSecsBuild()
        ok := (this.hsSec = "")
        for sc in this.hsSecs {
            if sc[1] = this.hsSec
                ok := true
        }
        if !ok
            this.hsSec := ""
        this.Filter(true)
    }

    static KeysOK() => this.g && this.cur = "cheat" && WinActive("ahk_id " this.g.Hwnd)

    static ListOK() => this.KeysOK() && this.hsMode = "list"

    static BackOK() {
        if !this.ListOK()
            return false
        try {
            if ControlGetFocus("ahk_id " this.g.Hwnd) = this.q.Hwnd && this.q.Value != ""
                return false
        }
        return true
    }

    static FocusSearch() {
        this.q.Focus()
        DllCall("SendMessageW", "Ptr", this.q.Hwnd, "UInt", 0xB1, "Ptr", 0, "Ptr", -1)
    }

    static Fresh() => (A_TickCount - this.hsOpenTick < 450)

    static OpenSec(cat) {
        this.SwitchSubTab(() => Settings.ChangeSection(cat), 174, this.H,
            [this.hsHead, this.hsSub, this.hsHintTop])
    }

    static ChangeSection(cat) {
        this.hsOpenTick := A_TickCount
        this.hsSec := cat
        this.hsChip := "all"
        this.hsOff := 0
        clearQuery := cat = "" && this.q.Value != ""
        if clearQuery
            this.q.Value := ""
        this.Filter(false, clearQuery)
    }

    static HsBack() {
        controls := [this.hsHead, this.hsSub, this.hsHintTop]
        if this.q.Value != ""
            controls.Push(this.sf, this.q)
        this.SwitchSubTab(() => Settings.ChangeSection(""), 174, this.H, controls)
    }

    static HsHeadClick() {
        if this.hsMode != "list"
            return
        p := UI.CursorIn(this.hsHead)
        if p[1] < 440 * (A_ScreenDPI / 96)
            this.HsBack()
    }

    static HsLayout() {
        sec := (this.hsMode = "list")
        this.footerLine.Visible := sec
        this.gridc.Visible := !sec
        if sec
            Motion.Stop(this.gridc.Hwnd)
        this.hsHintTop.Visible := !sec
        for c in [this.hsChips, this.hs, this.hsDet, this.hsCopyBtn, this.hsFavBtn, this.hsHints]
            c.Visible := sec
        if !sec
            this.GridDraw()
    }

    static SearchDraw() {
        this.sf.GetPos(, , &pw, &ph)
        st := {focus: this.qFocus, count: HS_LIST.Length, text: this.q.Value, alt: this.hsAlt}
        Gfx.SetImage(this.sf, Gfx.SearchBitmap(pw, ph, st))
        FitSearchEdit(this.sf, this.q, st)
        this.q.Redraw()
    }

    static SearchClick() {
        p := UI.CursorIn(this.sf)
        ControlGetPos(, , &pw, , this.sf.Hwnd)
        if this.q.Value != "" && p[1] >= pw - 46 * (A_ScreenDPI / 96) {
            this.q.Value := ""
            this.Filter()
            this.q.Focus()
            return
        }
        this.q.Focus()
    }

    static GridData() {
        cats := []
        for i, sc in this.hsSecs {
            if i < this.hsSecs.Length
                cats.Push(sc)
        }
        top := [], used := Map()
        loop Min(3, cats.Length) {
            best := 0
            for j, sc in cats {
                if used.Has(j)
                    continue
                if !best || sc[2] > cats[best][2]
                    best := j
            }
            used[best] := true
            top.Push(cats[best])
        }
        rest := []
        for j, sc in cats {
            if !used.Has(j)
                rest.Push(sc)
        }
        fav := this.hsSecs[this.hsSecs.Length]
        if fav[2] > 0
            rest.Push(fav)
        return {top: top, rest: rest, total: HS_LIST.Length, hot: 0}
    }

    static GridDraw(animate := false) {
        if !this.gridState
            return
        this.gridState.phases := Map()
        this.gridState.off := this.gridOff
        this.gridState.hot := this.gridHot
        this.gridc.GetPos(, , &pw, &ph)
        st := this.gridState
        if !(animate && Motion.enabled && Motion.SectionHover(this.gridc, pw, ph, st, cx => Gfx.DrawGrid(cx, st))) {
            Motion.Stop(this.gridc.Hwnd)
            Gfx.SetImage(this.gridc, Gfx.GridBitmap(pw, ph, st))
        }
        this.gridOff := this.gridState.off
    }

    static GridAt() {
        p := UI.CursorIn(this.gridc)
        ControlGetPos(, , &pw, &ph, this.gridc.Hwnd)
        return this.GridHit(p, pw, ph, A_ScreenDPI / 96, this.gridState.rest.Length, this.gridOff)
    }

    static GridHit(p, pw, ph, s, count, off) {
        if p[1] < 0 || p[2] < 0 || p[1] >= pw || p[2] >= ph
            return 0
        if p[1] >= pw - Gfx.GridGutter * s
            return (p[2] >= Gfx.GridTop * s && Gfx.GridHeight(s, count) > ph) ? -1 : 0
        for i, r in Gfx.GridRects(pw, ph, s, count, off) {
            if i > 3 && p[2] < Gfx.GridTop * s
                break
            if p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return i
        }
        return 0
    }

    static GridHover(hot) {
        if hot
            this.GridTick()
        else {
            this.gridHot := 0
            this.GridDraw(true)
        }
    }

    static GridTick() {
        a := this.GridAt()
        if a < 0
            a := 0
        if a != this.gridHot {
            this.gridHot := a
            this.GridDraw(true)
        }
    }

    static GridClick() {
        if this.Fresh()
            return
        a := this.GridAt()
        if a <= 0
            return
        st := this.gridState
        if a <= 3 && a > st.top.Length
            return
        this.OpenSec(a <= 3 ? st.top[a][1] : st.rest[a - 3][1])
    }

    static GridMax() {
        if !this.gridState || !this.gridc
            return 0
        ControlGetPos(, , , &ph, this.gridc.Hwnd)
        return Max(0, Gfx.GridHeight(A_ScreenDPI / 96, this.gridState.rest.Length) - ph)
    }

    static GridDrag() {
        mx := this.GridMax()
        if mx <= 0
            return
        ControlGetPos(, , , &ph, this.gridc.Hwnd)
        s := A_ScreenDPI / 96
        top := Gfx.GridTop * s
        track := ph - top
        thumb := Max(28 * s, track * track / (track + mx))
        y := UI.CursorIn(this.gridc)[2] - top
        grab := y - this.gridOff / mx * (track - thumb)
        if grab < 0 || grab > thumb
            grab := thumb / 2
        loop {
            p := UI.CursorIn(this.gridc)
            this.gridOff := Min(Max((p[2] - top - grab) / (track - thumb), 0), 1) * mx
            this.GridDraw()
            if !GetKeyState("LButton", "P")
                break
            Sleep(15)
        }
    }

    static HsItem(idx) => (idx >= 1 && idx <= HS_LIST.Length) ? HS_LIST[idx] : 0

    static HsMatch(it) {
        if this.hsTerms.Length = 0
            return true
        for t in this.hsTerms {
            if InStr(it.trig, t, "Locale") || InStr(it.txt, t, "Locale")
                return true
        }
        return false
    }

    static Filter(keepOff := false, updateSearch := true) {
        q := Trim(this.q.Value)
        alt := (q = "") ? "" : ConvLayout(q)
        this.hsTerms := []
        this.hsAlt := ""
        if q != ""
            this.hsTerms.Push(q)
        if alt != "" && alt != q {
            this.hsTerms.Push(alt)
            this.hsAlt := alt
        }

        pool := []
        favN := 0
        for it in HS_LIST {
            if Cfg.IsFav(it)
                favN++
            if this.hsSec = "Избранное" {
                if !Cfg.IsFav(it)
                    continue
            } else if this.hsSec != "" && it.cat != this.hsSec
                continue
            if this.HsMatch(it)
                pool.Push(it)
        }
        if this.hsSec = "Избранное" && !favN {
            this.ChangeSection("")
            return
        }
        pool := TrgRankSort(pool, this.hsTerms)
        this.hsSecs[-1][2] := favN
        this.gridState := this.GridData()

        favIn := 0, immediate := 0
        cnt := Map()
        for it in pool {
            if it.sendNow
                immediate++
            if Cfg.IsFav(it)
                favIn++
            cnt[it.cat] := cnt.Get(it.cat, 0) + 1
        }
        chips := [["Все", pool.Length, "all"]]
        if immediate
            chips.Push(["Сразу", immediate, "sendNow"])
        if favIn > 0 && this.hsSec != "Избранное"
            chips.Push(["Избранное", favIn, "fav"])
        if this.hsSec = "" || this.hsSec = "Избранное" {
            for i, sc in this.hsSecs {
                if i < this.hsSecs.Length && cnt.Has(sc[1])
                    chips.Push([sc[1], cnt[sc[1]], sc[1]])
            }
        }
        ok := false
        for c in chips {
            if c[3] = this.hsChip
                ok := true
        }
        if !ok
            this.hsChip := "all"
        this.hsChipList := chips

        buckets := Map()
        rowsN := 0
        for it in pool {
            switch this.hsChip {
                case "sendNow":
                    if !it.sendNow
                        continue
                case "fav":
                    if !Cfg.IsFav(it)
                        continue
                default:
                    if this.hsChip != "all" && it.cat != this.hsChip
                        continue
            }
            if !buckets.Has(it.cat)
                buckets[it.cat] := []
            buckets[it.cat].Push(it)
            rowsN++
        }
        this.hsRowsN := rowsN

        ents := []
        y := 8
        group := (this.hsSec = "" || this.hsSec = "Избранное")
        for i, sc in this.hsSecs {
            if i = this.hsSecs.Length || !buckets.Has(sc[1])
                continue
            if group {
                ents.Push({hdr: true, cat: sc[1], n: buckets[sc[1]].Length, y: y, h: 30})
                y += 30
            }
            for it in buckets[sc[1]] {
                ents.Push({hdr: false, it: it, y: y, h: 55})
                y += 55
            }
        }
        this.hsEnts := ents
        this.hsTotal := y + 8

        found := false
        for e in ents {
            if !e.hdr && e.it.idx = this.hsSel {
                found := true
                break
            }
        }
        if !found {
            this.hsSel := 0
            for e in ents {
                if !e.hdr {
                    this.hsSel := e.it.idx
                    break
                }
            }
        }
        if !keepOff
            this.hsOff := 0
        this.hsHot := 0
        previousMode := this.hsMode
        this.hsMode := (this.hsSec != "" || q != "") ? "list" : "grid"
        this.HsHeadDraw(pool.Length)
        if updateSearch
            this.SearchDraw()
        if this.hsMode = "list" {
            this.ChipsDraw()
            this.HsDraw()
            this.DetDraw()
        }
        if this.cur = "cheat" {
            this.HsLayout()
            if previousMode != this.hsMode && DllCall("IsWindowVisible", "Ptr", this.g.Hwnd) {
                rc := Buffer(16)
                NumPut("Int", Gfx.Px(this.SIDE), "Int", Gfx.Px(this.H - this.STRIP), "Int", Gfx.Px(this.W), "Int", Gfx.Px(this.H), rc)
                Winter.UpdatePage(Map(), rc)
            }
        }
    }

    static HsHeadDraw(n) {
        back := this.hsMode = "list"
        title := this.hsSec != "" ? this.hsSec : (back ? "Результаты поиска" : "Памятка")
        crumb := back ? "Памятка / " title : ""
        sub := n " " Plural(n, "ответ", "ответа", "ответов") (back ? " · выбери, чтобы скопировать" : " · выбери раздел, чтобы открыть")
        this.hsHead.GetPos(, , &w, &h)
        this.hsSub.GetPos(, , &sw, &sh)
        Gfx.SetImage(this.hsHead, Gfx.TrgHeadBitmap(w, h, {part: "main", back: back, crumb: crumb, title: title}))
        Gfx.SetImage(this.hsSub, Gfx.TrgHeadBitmap(sw, sh, {part: "sub", sub: sub}))
    }

    static ChipsDraw() {
        this.hsChips.GetPos(, , &pw, &ph)
        sel := 1
        for i, c in this.hsChipList {
            if c[3] = this.hsChip
                sel := i
        }
        st := {chips: this.hsChipList, sel: sel, hot: Hover.Index(this.hsChips), rects: []}
        Gfx.SetImage(this.hsChips, Gfx.ChipsBitmap(pw, ph, st))
        this.hsChipRects := st.rects
    }

    static ChipClick() {
        if this.Fresh()
            return
        p := UI.CursorIn(this.hsChips)
        for i, r in this.hsChipRects {
            if p[1] >= r[1] && p[1] < r[1] + r[2] {
                this.hsChip := this.hsChipList[i][3]
                this.Filter()
                return
            }
        }
    }

    static CycleChip(d) {
        n := this.hsChipList.Length
        if n < 2
            return
        cur := 1
        for i, c in this.hsChipList {
            if c[3] = this.hsChip
                cur := i
        }
        this.hsChip := this.hsChipList[Mod(cur - 1 + d + n, n) + 1][3]
        this.Filter()
    }

    static MoveSel(d) {
        ents := this.hsEnts
        cur := 0
        for i, e in ents {
            if !e.hdr && e.it.idx = this.hsSel
                cur := i
        }
        i := cur + d
        while i >= 1 && i <= ents.Length && ents[i].hdr
            i += d
        if i < 1 || i > ents.Length
            return
        this.hsSel := ents[i].it.idx
        s := A_ScreenDPI / 96
        ControlGetPos(, , , &ph, this.hs.Hwnd)
        top := ents[i].y * s
        if i > 1 && ents[i - 1].hdr
            top -= ents[i - 1].h * s
        bot := (ents[i].y + ents[i].h) * s
        if top < this.hsOff
            this.hsOff := top - 4 * s
        else if bot > this.hsOff + ph
            this.hsOff := bot - ph + 6 * s
        this.HsDraw()
        this.DetDraw()
    }

    static DetDraw() {
        if !this.hsDet
            return
        this.hsDet.GetPos(, , &pw, &ph)
        sel := this.HsItem(this.hsSel)
        fav := sel ? Cfg.IsFav(sel) : false
        st := {it: sel, fav: fav, terms: this.hsTerms, text: sel ? Fill(sel.fn ? sel.txt : GenderReply(sel)) : "", alt: sel ? sel.alt : "", showCat: true}
        Gfx.SetImage(this.hsDet, Gfx.DetBitmap(pw, ph, st))
        if this.hsFavBtn
            UI.BtnSet(this.hsFavBtn, fav ? "В избранном" : "Избранное", fav ? "starf" : "star")
    }

    static CopyTrig() {
        it := this.HsItem(this.hsSel)
        if !it
            return
        A_Clipboard := it.trig
        UI.BtnFlash(this.hsCopyBtn, "Скопировано")
    }

    static FavToggle(it := 0) {
        if !it
            it := this.HsItem(this.hsSel)
        if !it || !Cfg.ToggleFav(it)
            return
        if this.gridc
            this.Filter(true)
        if this.cur = "trig"
            TrgPage.Refresh(true, true)
    }

    static HsMax() {
        ControlGetPos(, , , &ph, this.hs.Hwnd)
        return Max(0, this.hsTotal * (A_ScreenDPI / 96) - ph)
    }

    static HsDraw(animate := false) {
        this.hs.GetPos(, , &pw, &ph)
        this.hsOff := Min(Max(this.hsOff, 0), this.HsMax())
        msg := (this.hsSec = "Избранное" && this.hsTerms.Length = 0) ? "В избранном пока пусто" : "Ничего не найдено"
        st := {ents: this.hsEnts, off: this.hsOff, hot: this.hsHot, sb: this.hsSb, total: this.hsTotal
            , sel: this.hsSel, terms: this.hsTerms, msg: msg}
        hb := Gfx.ListBitmap(pw, ph, st)
        if animate
            Motion.Bitmap(this.hs, hb)
        else {
            Motion.Stop(this.hs.Hwnd, true)
            Gfx.SetImage(this.hs, hb)
        }
    }

    static HsAt() {
        p := UI.CursorIn(this.hs)
        ControlGetPos(, , &pw, &ph, this.hs.Hwnd)
        s := A_ScreenDPI / 96
        if p[1] < 0 || p[2] < 0 || p[1] >= pw || p[2] >= ph
            return [0, false, false]
        if p[1] >= pw - 14 * s && this.HsMax() > 0
            return [0, true, false]
        y := p[2] + this.hsOff
        for i, e in this.hsEnts {
            if !e.hdr && y >= e.y * s && y < (e.y + e.h - 2) * s && p[1] >= 8 * s && p[1] < pw - 8 * s
                return [i, false, p[1] >= pw - 8 * s - 40 * s]
        }
        return [0, false, false]
    }

    static HsHover(hot) {
        if hot
            this.HsTick()
        else {
            this.hsHot := 0
            this.hsSb := false
            this.HsDraw(true)
        }
    }

    static HsTick() {
        a := this.HsAt()
        if a[1] != this.hsHot || a[2] != this.hsSb {
            this.hsHot := a[1]
            this.hsSb := a[2]
            this.HsDraw(true)
        }
    }

    static HsClick(dbl := false) {
        if this.Fresh()
            return
        a := this.HsAt()
        if a[2] {
            this.HsDrag()
            return
        }
        if !a[1]
            return
        it := this.hsEnts[a[1]].it
        this.hsSel := it.idx
        if a[3]
            return this.FavToggle(it)
        this.HsDraw()
        this.DetDraw()
        if dbl
            this.CopyTrig()
    }

    static HsDrag() {
        mx := this.HsMax()
        if mx <= 0
            return
        ControlGetPos(, , , &ph, this.hs.Hwnd)
        loop {
            p := UI.CursorIn(this.hs)
            this.hsOff := Min(Max(p[2] / ph, 0), 1) * mx
            this.HsDraw()
            if !GetKeyState("LButton", "P")
                break
            Sleep(15)
        }
    }

    static OnWheel(steps) {
        if PgoDlg.g
            return PgoDlg.OnWheel(steps)
        if LoginDlg.g
            return LoginDlg.OnWheel(steps)
        if this.g && this.cur = "pgo"
            return PgoPage.OnWheel(steps)
        if BindDlg.g
            return BindDlg.OnWheel(steps)
        if this.g && this.cur = "binds" && this.bindTab = 2
            return MyBinds.OnWheel(steps)
        if this.g && this.cur = "binds" {
            MouseGetPos(, , &win)
            if win != this.g.Hwnd
                return
            this.BindScroll(-Round(steps))
            return 0
        }
        if this.g && this.cur = "set" && this.lgCv
            return this.LgWheel(steps)
        if this.g && this.cur = "trig"
            return TrgPage.OnWheel(steps)
        if this.g && this.cur = "themes" {
            switch ThemePage.sub {
                case "icons": return IconDlg.OnWheel(steps)
                case "fonts": return PickList.Wheel(steps) ? 0 : ""
                case "themes": return ThemePage.OnWheel(steps)
            }
            return
        }
        if this.g && this.cur = "cheat" && this.hsMode = "grid" {
            MouseGetPos(, , , &ctl, 2)
            if ctl != this.gridc.Hwnd || UI.CursorIn(this.gridc)[2] < Gfx.GridTop * A_ScreenDPI / 96
                return
            if UI.ScrollBy(this, "gridOff", steps, 68, this.GridMax())
                this.GridDraw()
            return 0
        }
        if !this.g || !this.hs || this.cur != "cheat" || this.hsMode != "list"
            return
        MouseGetPos(, , , &ctl, 2)
        if ctl != this.hs.Hwnd
            return
        if UI.ScrollBy(this, "hsOff", steps, 68, this.HsMax())
            this.HsDraw()
        return 0
    }

    static ApplyFirstRun() {
        this.MainRefresh()
        if !this.f.Has("gender")
            return
        UI.SegSet(this.f["gender"], Cfg.Gender)
        this.f["dis"].Value := Cfg.Dis
        this.f["gadis"].Value := Cfg.DisGA
        this.f["zgadis"].Value := Cfg.DisZGA
        this.f["chdis"].Value := Cfg.DisCH
    }

    static WatchChoice(ctrl, callback) {
        ctrl.OnEvent("Click", callback)
        ctrl.OnEvent("DoubleClick", callback)
    }

    static SaveTriggerScope() {
        enabled := UI.SegGet(this.f["triggerScope"]) = 2
        if !SaveOption(enabled ? 1 : 0, "App", "AllWindows", "режим триггеров") {
            UI.SegSet(this.f["triggerScope"], Cfg.AllWindows ? 2 : 1)
            return
        }
        Cfg.AllWindows := enabled
    }

    static SaveGender() {
        gender := UI.SegGet(this.f["gender"])
        if gender = Cfg.Gender
            return
        if !SaveSettings(path => Cfg.WriteGender(path, gender), "пол персонажа") {
            UI.SegSet(this.f["gender"], Cfg.Gender)
            return
        }
        Cfg.Gender := gender
    }

    static SaveZone() {
        mode := UI.SegGet(this.f["zone"])
        if mode = Cfg.ZoneMode
            return
        if !SaveOption(mode, "Zones", "MODE") {
            UI.SegSet(this.f["zone"], Cfg.ZoneMode)
            return
        }
        Cfg.ZoneMode := mode
    }

    static SaveMode() {
        mode := UI.SegGet(this.f["clickerMode"]) = 2 ? "toggle" : "hold"
        if mode = Cfg.ClickerMode
            return
        if !SaveOption(mode, "Clicker", "Mode") {
            UI.SegSet(this.f["clickerMode"], Cfg.ClickerMode = "toggle" ? 2 : 1)
            return
        }
        Cfg.ClickerMode := mode
        Clicker.Apply()
    }

    static SaveKey(id, ctrl) {
        key := UI.KeyGet(ctrl)
        if !SaveOption(key, "Binds", "KEY" id) {
            UI.KeySet(ctrl, Cfg.Keys.Get(id, ""))
            return
        }
        Cfg.Keys[id] := key
        Binds.Apply()
    }

    static SaveField(name, ctrl, finished := false) {
        static fields := Map(
            "dis", ["Dis", "Discord", "dis"],
            "gadis", ["DisGA", "Discord", "gadis"],
            "zgadis", ["DisZGA", "Discord", "zgadis"],
            "chdis", ["DisCH", "Discord", "chdis"],
            "settime", ["SetTime", "Settimelocal", "Settimelocal"],
            "fraction", ["Fraction", "Fraction", "Fraction", 0],
            "dim", ["Dimension", "Dimension", "Dimension", 0],
            "fam", ["Fam", "fam", "fam", 0],
            "issueDelay", ["IssueDelay", "App", "IssueDelay", 0, Cfg.MaxDelay],
            "clickerInterval", ["ClickerInterval", "Clicker", "Interval", 10, 10000])
        spec := fields[name], prop := spec[1], value := Trim(ctrl.Value)
        if spec.Length >= 4 {
            ; Reject a nonnumeric edit without the native ES_NUMBER balloon or beep.
            if RegExMatch(ctrl.Value, "[^0-9]") {
                ctrl.Value := Cfg.%prop%
                return
            }
            if !IsInteger(value) || Integer(value) < spec[4] || (spec.Length = 5 && Integer(value) > spec[5]) {
                if finished {
                    ctrl.Value := Cfg.%prop%
                    if spec.Length = 5
                        Toast("Допустимый диапазон от " spec[4] " до " spec[5] " мс")
                }
                return
            }
            value := Integer(value)
        }
        if value == Cfg.%prop%
            return
        if !SaveOption(value, spec[2], spec[3]) {
            ctrl.Value := Cfg.%prop%
            return
        }
        Cfg.%prop% := value
        if name = "clickerInterval"
            Clicker.Apply()
    }
}

FitSearchEdit(sf, q, st) {
    ControlGetPos(&sx, , &sw, , sf.Hwnd)
    ControlGetPos(&ex, &ey, , &eh, q.Hwnd)
    res := st.HasProp("reserve") ? Round(st.reserve) : Round(70 * A_ScreenDPI / 96)
    nw := Max(40, sx + sw - res - ex)
    DllCall("SetWindowPos", "Ptr", q.Hwnd, "Ptr", 0, "Int", ex, "Int", ey, "Int", nw, "Int", eh, "UInt", 0x14)
}

class TrgPage {
    static pick := 0, bCancel := 0, multi := false, marked := Map(), anchor := 0

    static PickForBind(i, b) {
        this.ClearSelection()
        step := b.steps[i]
        linked := step.t = "trigger" ? MyBinds.FindLinkedTrigger(step.v) : 0
        this.pick := {bind: b, index: MyBinds.sel, step: i, linked: linked, sec: this.sec, query: this.q ? this.q.Value : ""
            , filt: this.filt, sel: this.sel, off: this.off}
        if this.q
            this.q.Value := ""
        this.sec := linked ? linked.cat : ""
        this.filt := "all", this.sel := 0, this.off := 0
        this.hot := 0, this.hotChip := 0, this.hotKey := ""
        Settings.Go("trig")
    }

    static EndPick(returnToBind) {
        p := this.pick
        this.pick := 0
        this.q.Value := p.query
        this.sec := p.sec, this.filt := p.filt, this.sel := p.sel, this.off := p.off
        if !returnToBind || !MyBinds.items.Has(p.index) || MyBinds.items[p.index] != p.bind
            return 0
        MyBinds.sel := p.index
        return p.step
    }

    static ChooseTrigger(it) {
        p := this.pick
        if !p || !p.bind.steps.Has(p.step) || (it.fn && !it.live)
            return
        p.bind.steps[p.step] := {t: "trigger", v: it.cat "|" it.trig}
        MyBinds.QueueSave()
        Settings.Go("binds")
    }

    static ItemCount() => this.sec = "" ? this.tiles.Length : this.cards.Length + !(this.pick || this.multi)

    static hd := 0, hd2 := 0, bSave := 0, bLoad := 0, bNew := 0, sf := 0, q := 0, cv := 0
    static qFocus := false, sec := "", filt := "all", off := 0, sel := 0
    static hot := 0, hotStar := false, hotChip := 0, hotKey := "", st := 0
    static terms := [], alt := "", cards := [], tiles := [], chipList := [], allN := 0, secN := 0, cue := ""

    static Short(cat) {
        static m := Map("Ответы игрокам", "Ответы")
        return m.Get(cat, cat)
    }

    static Guide() {
        msg := "Как создать триггер"
            . "`n1. Нажмите «Новый», выберите раздел и введите свободное сокращение без пробелов, например .проверю."
            . "`n2. В поле «Полный текст» напишите «Сейчас проверю ваше обращение». Для проверки оставьте «Отправить сразу» выключенным и нажмите «Создать триггер»."
            . "`n`nКак использовать"
            . "`nОткройте чат в GTA5, введите .проверю и нажмите пробел. Вместо сокращения появится ваш текст. Его можно дополнить и отправить клавишей Enter."
            . "`n`nКак изменить триггер"
            . "`nНайдите его через поиск или откройте нужный раздел. Нажмите на карточку, внесите изменения и нажмите «Сохранить». Если включить «Отправить сразу», биндер сам нажмёт Enter после подстановки."
        TrgPrompt.Open("Как пользоваться триггерами", StrSplit(msg, "`n`n"), "Понятно", "bolt", 0)
    }

    static Build() {
        S := Settings
        g := S.g
        S.BeginPage("trig")
        this.helpBtn := UI.Btn(g, 320, 69, 26, 26, "?", () => TrgPage.Guide(), "guide")
        UI.ToFront(this.helpBtn)
        S.pg.Push(this.helpBtn)
        this.hd := g.Add("Text", "x220 y54 w288 h50 +0xE +0x100 +0x4000000", "")
        this.hd.OnEvent("Click", (*) => TrgPage.HeadClick())
        this.hd.OnEvent("DoubleClick", (*) => TrgPage.HeadClick())
        this.hd2 := g.Add("Text", "x220 y104 w616 h20 +0xE +0x4000000", "")
        S.pg.Push(this.hd, this.hd2)
        this.bSave := UI.Btn(g, 516, 62, 104, 32, "Действия", () => TrgPage.Actions(), "io", Th.c.bg)
        this.bLoad := UI.Btn(g, 628, 62, 104, 32, "Выбрать", () => TrgPage.ToggleMulti(), "io", Th.c.bg)
        this.bNew := UI.Btn(g, 740, 62, 96, 32, "Новый", () => TrgPage.NewTrigger(), "p", Th.c.bg, "plus")
        S.pg.Push(this.bSave, this.bLoad, this.bNew)
        this.bCancel := UI.Btn(g, 660, 62, 176, 32, "Вернуться к макросу", () => Settings.Go("binds"), "g", Th.c.bg, "back")
        S.pg.Push(this.bCancel)

        sf := g.Add("Text", "x220 y128 w616 h38 +0xE +0x100", "")
        UI.ToBack(sf)
        sf.OnEvent("Click", (*) => TrgPage.SearchClick())
        sf.OnEvent("DoubleClick", (*) => TrgPage.SearchClick())
        UI.Font_(g, "s11 norm")
        q := g.Add("Edit", Format("x{} y128 w{} r1 Background{} c{} -E0x200 -Border", 220 + 44, 500, UI.FIELD, Th.s.hi), "")
        ControlGetPos(, &fy, , &fh, sf.Hwnd)
        ControlGetPos(&ex, , &ew, , q.Hwnd)
        eh := UI.TextH(q) + 2
        DllCall("SetWindowPos", "Ptr", q.Hwnd, "Ptr", 0, "Int", ex, "Int", fy + (fh - eh) // 2, "Int", ew, "Int", eh, "UInt", 0x14)
        q.OnEvent("Change", (*) => TrgPage.OnQuery())
        q.OnEvent("Focus", (*) => (TrgPage.qFocus := true, TrgPage.SearchDraw()))
        q.OnEvent("LoseFocus", (*) => (TrgPage.qFocus := false, TrgPage.SearchDraw()))
        UI.ToFront(q)
        this.sf := sf
        q.searchFrame := sf.Hwnd
        this.q := q
        S.pg.Push(sf, q)

        cv := g.Add("Text", Format("x220 y174 w{} h384 +0xE +0x100", S.CW + Gfx.GridGutter), "")
        cv.OnEvent("Click", (*) => TrgPage.CvClick())
        cv.OnEvent("DoubleClick", (*) => TrgPage.multi ? 0 : TrgPage.CvClick())
        Hover.Add(cv, (hot) => TrgPage.CvHover(hot), true)
        this.cv := cv
        S.pg.Push(cv)

        hints := g.Add("Text", Format("x{} y{} w{} h{} +0xE", S.SIDE, S.H - S.STRIP + 1, S.W - S.SIDE, S.STRIP - 1), "")
        hints.GetPos(, , &hw, &hh)
        Gfx.SetImage(hints, Gfx.HintsBitmap(hw, hh, "открыть"))
        Winter.AddCards(hints)
        S.pg.Push(hints)

        HotIf(HotCond("trgKeys", (*) => TrgPage.KeysOK()))
        Hotkey("Up", (*) => TrgPage.Move(-3), "On")
        Hotkey("Down", (*) => TrgPage.Move(3), "On")
        Hotkey("Enter", (*) => TrgPage.Activate(), "On")
        Hotkey("NumpadEnter", (*) => TrgPage.Activate(), "On")
        Hotkey("Tab", (*) => TrgPage.CycleChip(1), "On")
        Hotkey("+Tab", (*) => TrgPage.CycleChip(-1), "On")
        Hotkey("Escape", (*) => TrgPage.Back(), "On")
        Hotkey("^f", (*) => TrgPage.FocusSearch(), "On")
        HotIf(HotCond("trgHorizontal", (*) => TrgPage.KeysOK() && (!TrgPage.qFocus || TrgPage.q.Value = "" || TrgPage.sel > 0)))
        Hotkey("Left", (*) => TrgPage.Move(-1), "On")
        Hotkey("Right", (*) => TrgPage.Move(1), "On")
        HotIf(HotCond("trgSelectAll", (*) => TrgPage.KeysOK() && (TrgPage.multi || !TrgPage.qFocus)))
        Hotkey("^sc01E", (*) => (TrgPage.SelectAll(true), KeyWait("sc01E")), "On")
        HotIf(HotCond("trgKeysNoQ", (*) => TrgPage.KeysOK() && !TrgPage.qFocus))
        Hotkey("Backspace", (*) => TrgPage.Back(), "On")
        HotIf()
        this.cue := ""
    }

    static KeysOK() => Settings.g && Settings.cur = "trig" && WinActive("ahk_id " Settings.g.Hwnd)

    static ParseTerms() {
        q := Trim(this.q.Value)
        this.terms := []
        this.alt := ""
        if q != "" {
            this.terms.Push(q)
            a := ConvLayout(q)
            if a != "" && a !== q {
                this.terms.Push(a)
                this.alt := a
            }
        }
    }

    static Match(it) {
        if this.terms.Length = 0
            return true
        for t in this.terms {
            if InStr(it.trig, t, "Locale") || InStr(it.txt, t, "Locale") || InStr(it.cat, t, "Locale")
                return true
        }
        return false
    }

    static InSec(it) {
        if this.sec = "*"
            return true
        if this.sec = "Избранное"
            return Cfg.IsFav(it)
        return it.cat = this.sec
    }

    static BuildTiles() {
        cnt := Map()
        order := []
        favN := 0
        this.secN := 0
        for it in TrgStore.VisibleItems() {
            if this.pick && it.fn && !it.live
                continue
            this.secN++
            if !cnt.Has(it.cat) {
                cnt[it.cat] := 0
                order.Push(it.cat)
            }
            cnt[it.cat] += 1
            if Cfg.IsFav(it)
                favN += 1
        }
        list := []
        for cat in order
            list.Push([cat, cnt[cat]])
        loop list.Length - 1 {
            i := A_Index + 1
            v := list[i]
            j := i - 1
            while j >= 1 && list[j][2] < v[2] {
                list[j + 1] := list[j]
                j -= 1
            }
            list[j + 1] := v
        }
        if favN > 0
            list.Push(["Избранное", favN])
        this.tiles := list
    }

    static BuildCards() {
        pool := []
        secN := 0
        for it in TrgStore.VisibleItems() {
            if (this.pick && it.fn && !it.live) || !this.InSec(it)
                continue
            secN += 1
            if this.Match(it)
                pool.Push(it)
        }
        rec := Map()
        for i, k in Cfg.Recent
            rec[k] := i
        nFav := 0
        nRec := 0, immediate := 0
        kinds := Map("own", 0, "mod", 0, "base", 0)
        out := []
        for it in pool {
            f := Cfg.IsFav(it)
            r := rec.Has(it.cat "|" it.trig)
            if f
                nFav += 1
            if r
                nRec += 1
            kind := TrgStore.Kind(it)
            kinds[kind]++
            sends := it.sendNow && !it.off
            if sends
                immediate++
            if this.filt = "all" || (this.filt = "sendNow" && sends) || (this.filt = "fav" && f) || (this.filt = "rec" && r) || this.filt = kind
                out.Push(it)
        }
        this.chipList := [["Все", pool.Length, "all"]]
        visible := this.filt = "all"
        for chip in [["Сразу", immediate, "sendNow"], ["Избр.", nFav, "fav"], ["Недавние", nRec, "rec"], ["Свои", kinds["own"], "own"], ["Изм.", kinds["mod"], "mod"], ["Базовые", kinds["base"], "base"]] {
            if chip[2] > 0 {
                this.chipList.Push(chip)
                if chip[3] = this.filt
                    visible := true
            }
        }
        if !visible {
            this.filt := "all"
            this.ClearMarks()
            this.sel := 0
            out := pool
        }
        if this.filt != "rec"
            out := TrgRankSort(out, this.terms)
        if this.filt = "rec" {
            loop out.Length - 1 {
                i := A_Index + 1
                v := out[i]
                kv := rec[v.cat "|" v.trig]
                j := i - 1
                while j >= 1 && rec[out[j].cat "|" out[j].trig] > kv {
                    out[j + 1] := out[j]
                    j -= 1
                }
                out[j + 1] := v
            }
        }
        this.cards := out
        this.allN := pool.Length
        this.secN := secN
    }

    static Refresh(keepOff := false, animate := false) {
        if !this.cv
            return
        this.ParseTerms()
        if !keepOff
            this.off := 0
        if this.sec = ""
            this.BuildTiles()
        else {
            this.BuildCards()
            if this.sec = "Избранное" && !this.secN {
                this.ChangeSection("")
                return
            }
        }
        n := this.ItemCount()
        if this.sel > n
            this.sel := 0
        cue := (this.sec = "" || this.sec = "*") ? "Поиск по триггеру и тексту…" : "Поиск в разделе «" this.Short(this.sec) "»…"
        if cue != this.cue {
            this.cue := cue
            SendMessage(0x1501, 1, StrPtr(cue), this.q)
        }
        UI.BtnSet(this.bLoad, this.multi ? "Готово" : "Выбрать", "", this.multi ? "sel" : "io")
        if Settings.cur = "trig"
            this.bNew.Visible := !this.multi && !this.pick
        this.HeadDraw()
        this.SearchDraw()
        this.Draw(animate)
    }

    static HeadDraw() {
        this.hd.GetPos(, , &pw, &ph)
        this.hd2.GetPos(, , &pw2, &ph2)
        if this.sec = "" {
            n := this.secN
            st := {part: "main", back: false, crumb: "", title: "Триггеры"
                , sub: n " " Plural(n, "триггер", "триггера", "триггеров") " · выбери раздел, чтобы изменить"}
        } else {
            n := this.allN
            srch := (this.sec = "*")
            allView := srch && Trim(this.q.Value) = ""
            st := {part: "main", back: true, crumb: "Триггеры / " (srch ? (allView ? "Все" : "Поиск") : this.sec), title: srch ? (allView ? "Все триггеры" : "Результаты поиска") : this.sec
                , sub: n " " Plural(n, "триггер", "триггера", "триггеров") " · выбери, чтобы изменить"}
        }
        if this.multi
            st.sub := "Выбрано: " this.marked.Count " · Shift+клик — выделить или снять диапазон · Ctrl+A — все / ни одного"
        else if this.pick
            st.sub := "Шаг " this.pick.step " · " (this.sec = "" ? "Откройте раздел или найдите триггер через поиск" : "Нажмите на триггер, чтобы добавить его в макрос")
        st.helpX := 0
        bitmap := Gfx.TrgHeadBitmap(pw, ph, st)
        if bitmap {
            this.helpBtn.Move(220 + st.helpX, st.back ? 75 : 69)
            Gfx.SetImage(this.hd, bitmap)
        }
        Gfx.SetImage(this.hd2, Gfx.TrgHeadBitmap(pw2, ph2, {part: "sub", sub: st.sub}))
    }

    static SearchDraw() {
        this.sf.GetPos(, , &pw, &ph)
        cnt := this.secN
        st := {focus: this.qFocus, count: cnt, text: this.q.Value, alt: this.alt}
        Gfx.SetImage(this.sf, Gfx.SearchBitmap(pw, ph, st))
        FitSearchEdit(this.sf, this.q, st)
        this.q.Redraw()
    }

    static Draw(animate := false) {
        this.cv.GetPos(, , &pw, &ph)
        st := {}
        if this.sec = "" {
            st.mode := "tiles"
            st.tiles := this.tiles
        } else {
            st.mode := "cards"
            st.picking := !!this.pick
            st.multi := this.multi
            st.marked := this.marked
            st.linked := this.pick ? this.pick.linked : 0
            st.cards := this.cards
            st.chips := this.chipList
            sel := 1
            for i, c in this.chipList {
                if c[3] = this.filt
                    sel := i
            }
            st.chipSel := sel
            st.all := this.allN
            st.favs := Cfg.Favs
        }
        st.off := this.off
        st.hot := this.hot
        st.sel := this.sel
        st.hotStar := this.hotStar
        st.hotChip := this.hotChip
        st.phases := Map()
        if animate && st.mode = "tiles" && Motion.enabled
            && Motion.SectionHover(this.cv, pw, ph, st, cx => Gfx.DrawTrg(cx, st)) {
            this.off := st.off
            this.st := st
            return
        }
        hb := Gfx.TrgBitmap(pw, ph, st)
        this.off := st.off
        this.st := st
        if animate
            Motion.Bitmap(this.cv, hb)
        else {
            Motion.Stop(this.cv.Hwnd, true)
            Gfx.SetImage(this.cv, hb)
        }
    }

    static At() {
        st := this.st
        if !st
            return [0, ""]
        p := UI.CursorIn(this.cv)
        ControlGetPos(, , &pw, &ph, this.cv.Hwnd)
        if p[1] < 0 || p[2] < 0 || p[1] >= pw || p[2] >= ph
            return [0, ""]
        if st.mode = "cards" {
            for i, r in st.chipRects {
                if p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                    return [i, "chip"]
            }
            if p[2] < 38 * (A_ScreenDPI / 96)
                return [0, ""]
            for i, r in st.stars {
                if r && p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                    return [i, "star"]
            }
        }
        for i, r in st.rects {
            if p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, "item"]
        }
        return [0, ""]
    }

    static CvHover(hot) {
        if hot
            this.Tick()
        else {
            this.hot := 0
            this.hotChip := 0
            this.hotStar := false
            this.hotKey := ""
            this.Draw(true)
        }
    }

    static Tick() {
        a := this.At()
        key := a[1] "|" a[2]
        if key = this.hotKey
            return
        this.hotKey := key
        this.hot := (a[2] = "chip") ? 0 : a[1]
        this.hotChip := (a[2] = "chip") ? a[1] : 0
        this.hotStar := (a[2] = "star")
        this.Draw(true)
    }


    static CvClick() {
        a := this.At()
        i := a[1]
        switch a[2] {
        case "chip":
            this.ClearMarks()
            this.filt := this.chipList[i][3]
            this.sel := 0
            this.Refresh()
        case "star":
            Settings.FavToggle(this.cards[i])
        case "item":
            this.sel := i
            if !this.pick && this.sec != "" && this.cards.Has(i) && GetKeyState("Ctrl", "P") && !this.multi
                this.multi := true
            this.Open(i, GetKeyState("Shift", "P"))
        }
    }

    static Open(i, extend := false) {
        if this.sec = "" {
            if i >= 1 && i <= this.tiles.Length
                this.OpenSec(this.tiles[i][1])
        } else if this.pick {
            if this.cards.Has(i)
                this.ChooseTrigger(this.cards[i])
        } else if this.multi {
            if this.cards.Has(i) {
                uid := this.cards[i].uid
                if extend && this.anchor {
                    for j, card in this.cards {
                        if card.uid != this.anchor
                            continue
                        first := Min(i, j)
                        remove := this.marked.Has(uid)
                        loop Abs(i - j) + 1 {
                            id := this.cards[first + A_Index - 1].uid
                            if !remove
                                this.marked[id] := true
                            else if this.marked.Has(id)
                                this.marked.Delete(id)
                        }
                        return this.Refresh(true)
                    }
                }
                this.anchor := uid
                if this.marked.Has(uid)
                    this.marked.Delete(uid)
                else
                    this.marked[uid] := true
                this.Refresh(true)
            }
        } else if i > this.cards.Length
            this.NewTrigger()
        else
            TrgDlg.Open("edit", this.cards[i])
    }

    static OpenSec(cat) {
        Settings.SwitchSubTab(() => TrgPage.ChangeSection(cat), 54, 558)
    }

    static ChangeSection(cat) {
        this.ClearSelection()
        if this.q.Value != ""
            this.q.Value := ""
        this.sec := cat
        this.filt := "all"
        this.sel := 0
        this.hot := 0
        this.Refresh()
    }

    static GoRoot() {
        this.OpenSec("")
    }

    static Back() {
        if this.multi {
            this.ClearSelection()
            this.Refresh(true)
            return
        }
        if Trim(this.q.Value) != "" {
            this.q.Value := ""
            this.OnQuery()
            return
        }
        if this.sec != ""
            this.GoRoot()
        else if this.pick
            Settings.Go("binds")
    }

    static HeadClick() {
        if this.sec = ""
            return
        p := UI.CursorIn(this.hd)
        if p[1] < 300 * (A_ScreenDPI / 96)
            this.GoRoot()
    }

    static OnQuery() {
        this.ClearSelection()
        q := Trim(this.q.Value)
        if q != "" && this.sec = ""
            this.sec := "*"
        else if q = "" && this.sec = "*"
            this.sec := ""
        this.sel := 0
        this.Refresh()
    }

    static Activate() {
        n := this.ItemCount()
        if n = 0
            return
        if this.sel = 0
            this.sel := 1
        this.Open(this.sel)
    }

    static Move(d) {
        n := this.ItemCount()
        if n = 0
            return
        if this.sel = 0
            this.sel := 1
        else
            this.sel := Min(n, Max(1, this.sel + d))
        this.ScrollTo(this.sel)
        this.Draw()
    }

    static ScrollTo(i) {
        s := A_ScreenDPI / 96
        ControlGetPos(, , , &ph, this.cv.Hwnd)
        if this.sec = "" {
            y := ((i - 1) // 3) * 96 * s
            h := 82 * s
            vt := 0
        } else {
            y := 44 * s + ((i - 1) // 3) * 142 * s
            h := 128 * s
            vt := 44 * s
        }
        if y - this.off < vt
            this.off := y - vt
        else if y + h - this.off > ph - 6 * s
            this.off := y + h - ph + 6 * s
    }

    static CycleChip(d) {
        if this.sec = "" || this.chipList.Length < 2
            return
        i := 1
        for k, c in this.chipList {
            if c[3] = this.filt
                i := k
        }
        i := Mod(i - 1 + d + this.chipList.Length, this.chipList.Length) + 1
        this.ClearMarks()
        this.filt := this.chipList[i][3]
        this.sel := 0
        this.Refresh()
    }

    static FocusSearch() {
        this.q.Focus()
        DllCall("SendMessageW", "Ptr", this.q.Hwnd, "UInt", 0xB1, "Ptr", 0, "Ptr", -1)
    }

    static SearchClick() {
        p := UI.CursorIn(this.sf)
        ControlGetPos(, , &pw, , this.sf.Hwnd)
        if this.q.Value != "" && p[1] >= pw - 46 * (A_ScreenDPI / 96) {
            this.q.Value := ""
            this.OnQuery()
            this.q.Focus()
            return
        }
        this.q.Focus()
    }

    static ClearMarks() {
        this.anchor := 0
        this.marked.Clear()
    }

    static ClearSelection() {
        this.multi := false
        this.ClearMarks()
    }

    static ToggleMulti() {
        if this.pick
            return
        if this.sec = "" {
            this.sec := "*"
            this.filt := "all"
        }
        this.multi := !this.multi
        this.ClearMarks()
        this.Refresh(true)
    }

    static SelectAll(toggle := false) {
        if this.pick
            return
        if this.sec = "" {
            this.sec := "*"
            this.filt := "all"
            this.BuildCards()
        }
        this.multi := true
        this.anchor := 0
        if toggle && this.marked.Count = this.cards.Length
            this.ClearMarks()
        else {
            for it in this.cards
                this.marked[it.uid] := true
        }
        this.Refresh(true)
    }

    static RealSection() => this.sec != "" && this.sec != "*" && this.sec != "Избранное"

    static Actions() {
        if this.pick
            return
        rows := []
        if this.multi {
            rows.Push({tx:"Выбрать все показанные", ic:"check", on:false, fn:() => this.SelectAll()})
            if this.marked.Count {
                rows.Push({tx:"Снять выделение", ic:"close", on:false, fn:() => (this.ClearMarks(), this.Refresh(true))})
                rows.Push({tx:"Перенести выбранные…", ic:"upload", sep:true, on:false, fn:() => this.MoveSelected()})
                if this.ResetTargets(true).Length
                    rows.Push({tx:"Сбросить выбранные…", ic:"reload", on:false, fn:() => this.ResetChanges(true)})
                rows.Push({tx:"Удалить выбранные…", ic:"trash", on:false, fn:() => this.DeleteSelected()})
            }
        } else {
            rows.Push({tx:"Все триггеры", ic:"table", on:false, fn:() => this.OpenSec("*")})
            if this.ResetTargets(false).Length {
                label := this.sec = "" || this.sec = "*" ? "Сбросить все изменения…" : "Сбросить изменения в разделе…"
                rows.Push({tx:label, ic:"reload", on:false, fn:() => this.ResetChanges(false)})
            }
            if this.RealSection() {
                if this.sec != "Без раздела"
                    rows.Push({tx:"Удалить только раздел…", ic:"trash", on:false, fn:() => this.DeleteSection(false)})
                rows.Push({tx:"Удалить раздел с триггерами…", ic:"trash", on:false, fn:() => this.DeleteSection(true)})
            }
            rows.Push({tx:this.Scoped() ? "Экспорт раздела в JSON" : "Экспорт JSON", ic:"upload", sep:true, on:false, fn:() => this.SaveConfig()})
            rows.Push({tx:this.Scoped() ? "Импорт JSON в раздел" : "Импорт JSON", ic:"download", on:false, fn:() => TrgCfg.Open()})
        }
        CatMenu.Show(Settings.g, this.bSave, rows, 352)
    }

    static Selected() {
        items := []
        for it in TrgStore.All {
            if this.marked.Has(it.uid)
                items.Push(it)
        }
        return items
    }

    static MoveSelected() {
        items := this.Selected()
        if !items.Length
            return
        rows := []
        cats := TrgStore.Cats()
        if !InList(cats, "Без раздела")
            cats.Push("Без раздела")
        for cat in cats
            rows.Push({tx:cat, ic:HsCatIcon(cat), on:false, fn:this.MoveTo.Bind(this, items, cat)})
        rows.Push({tx:"Новый раздел…", ic:"plus", sep:true, on:false, fn:() => TrgPrompt.NewSection(items)})
        CatMenu.Show(Settings.g, this.bSave, rows, 352, true)
    }

    static MoveTo(items, cat, *) {
        ok := TrgStore.Batch(items, cat)
        this.FinishBatch(ok, "Триггеры перенесены")
    }

    static ResetTargets(selected) {
        items := []
        for it in TrgStore.All {
            if TrgStore.Kind(it) != "mod"
                continue
            if selected ? this.marked.Has(it.uid) : (this.sec = "" || this.InSec(it))
                items.Push(it)
        }
        if !selected && this.sec != "Избранное" {
            for key, it in TrgStore.Hidden {
                if this.sec = "" || this.sec = "*" || it.o.cat = this.sec
                    items.Push(it)
            }
        }
        return items
    }

    static ResetChanges(selected) {
        items := this.ResetTargets(selected)
        if !items.Length
            return
        scope := selected ? "выбранных триггеров" : (this.sec = "" || this.sec = "*" ? "всех встроенных триггеров" : "триггеров раздела «" this.sec "»")
        msg := "Сбросить изменения " scope " (" items.Length ")?`n`nИсходные текст, название и раздел будут восстановлены, отключённые триггеры будут включены. Собственные триггеры останутся без изменений."
        if !selected && this.sec != "Избранное"
            msg .= "`n`nУдалённые встроенные триггеры вернутся в исходные разделы."
        TrgPrompt.Open("Сброс триггеров", msg, "Сбросить", "reload", () => this.ApplyReset(items))
    }

    static ApplyReset(items) {
        result := TrgStore.BatchReset(items)
        if !result.ok
            return
        ; A moved trigger returns to its original category, which may empty this section.
        if this.RealSection() {
            remaining := false
            for it in TrgStore.All {
                if it.cat = this.sec {
                    remaining := true
                    break
                }
            }
            if !remaining {
                this.sec := ""
                this.q.Value := ""
            }
        }
        summary := "Сброшено: " result.restored
        if result.skipped
            summary .= " · Пропущено (имя занято): " result.skipped
        this.FinishBatch(result.ok, summary)
    }

    static DeleteSelected() {
        items := this.Selected()
        if items.Length
            TrgPrompt.Open("Удаление триггеров", "Удалить выбранные триггеры (" items.Length ")?", "Удалить", "trash", () => this.ApplyDelete(items))
    }

    static ApplyDelete(items) {
        ok := TrgStore.Batch(items)
        this.FinishBatch(ok, "Триггеры удалены")
    }

    static DeleteSection(withItems) {
        if !this.RealSection() || (!withItems && this.sec = "Без раздела")
            return
        items := []
        for it in TrgStore.VisibleItems() {
            if it.cat = this.sec
                items.Push(it)
        }
        msg := "Удалить раздел «" this.sec "»?`n`n" (withItems ? "Все его триггеры будут удалены (" items.Length ")." : "Все его триггеры будут перенесены в «Без раздела».")
        TrgPrompt.Open("Удаление раздела", msg, "Удалить", "trash", () => this.ApplySectionDelete(items, withItems))
    }

    static ApplySectionDelete(items, withItems) {
        ok := TrgStore.Batch(items, withItems ? "" : "Без раздела")
        if !ok
            return
        this.sec := ""
        this.q.Value := ""
        this.FinishBatch(ok, "Раздел удалён")
    }

    static FinishBatch(ok, msg) {
        if !ok
            return
        this.ClearSelection()
        this.sel := 0
        Settings.HsRefresh()
        this.Refresh()
        Toast(msg)
    }

    static NewTrigger() {
        cat := (this.sec = "" || this.sec = "*" || this.sec = "Избранное") ? "" : this.sec
        TrgDlg.Open("new", 0, cat)
    }

    static OnWheel(steps) => UI.ScrollList(this, steps, 70)

    static OnShow() {
        if !this.cv
            return
        for c in [this.bSave, this.bLoad, this.bNew]
            c.Visible := !this.pick
        this.bCancel.Visible := !!this.pick
        DllCall("SetFocus", "Ptr", Settings.g.Hwnd)
        this.Refresh(true)
        if this.pick && this.pick.linked {
            for i, it in this.cards {
                if it = this.pick.linked {
                    this.sel := i
                    this.ScrollTo(i)
                    this.Draw()
                    break
                }
            }
        }
    }

    static Scoped() => this.sec != "" && this.sec != "*"

    static ExportJson(&count := 0) {
        out := '{`n  "app": "MJBinder",`n  "version": 1,`n'
        if this.Scoped()
            out .= '  "section": ' Json.Q(this.sec) ',`n'
        out .= '  "triggers": [`n'
        count := 0
        for it in TrgStore.VisibleItems() {
            if this.Scoped() && !this.InSec(it)
                continue
            if count++
                out .= ",`n"
            out .= '    {"cat": ' Json.Q(it.cat) ', "trig": ' Json.Q(it.trig) ', "txt": ' Json.Q(it.txt) ', "female": ' Json.Q(it.female)
                . ', "custom": ' (it.custom ? "true" : "false") ', "off": ' (it.off ? "true" : "false")
                . ', "fav": ' (Cfg.IsFav(it) ? "true" : "false") ', "sendNow": ' (it.sendNow ? "true" : "false")
                . ', "ocat": ' Json.Q(it.o.cat) ', "otrig": ' Json.Q(it.o.trig)
                . ', "fn": ' (it.fn ? "true" : "false") "}"
        }
        return out "`n  ]`n}`n"
    }

    static SaveConfig() {
        suffix := this.Scoped() ? "_" RegExReplace(this.sec, '[\\/:*?"<>|\x00-\x1F]', "_") : ""
        try data := this.ExportJson(&count)
        catch as err
            return Toast("Не удалось сохранить триггеры: " err.Message, 3200)
        UI.ExportJsonFile("config_triggers" suffix, "Сохранить конфиг триггеров", "Конфиг", data,
            "Конфиг сохранён: " count " " Plural(count, "триггер", "триггера", "триггеров"))
    }

    static ParseConfig(path) {
        data := Json.Parse(FileRead(path, "UTF-8"))
        list := (data is Map) ? data.Get("triggers", "") : data
        if !(list is Array)
            throw Error("нет списка triggers")
        section := data is Map ? data.Get("section", "") : ""
        if !(section is String) || section = "*" || (section != "" && this.Scoped() && section != this.sec)
            throw Error("Файл предназначен для другого раздела")
        out := []
        out.section := this.Scoped() ? this.sec : section
        for e in list {
            if !(e is Map)
                throw Error("Некорректная запись №" A_Index)
            trig := Trim(String(e.Get("trig", "")))
            cat := Trim(String(e.Get("cat", "")))
            if out.section != "" && (out.section = "Избранное" ? !e.Get("fav", false) : cat != out.section)
                continue
            txt := String(e.Get("txt", "")), female := String(e.Get("female", ""))
            if !e.Get("custom", true) && e.Get("ocat", cat) = "Транслиты"
                continue
            if !e.Get("custom", true) && e.Get("ocat", cat) = "Команды" && e.Get("otrig", trig) = "/rskin" {
                e["otrig"] := "/rsk"
                if trig = "/rskin"
                    trig := "/rsk"
            }
            problem := TrgStore.FieldError(cat, trig, txt, female, female != "")
            if problem != ""
                throw Error("Запись №" A_Index " — " problem)
            out.Push({cat: cat, trig: trig, txt: txt, female: female, custom: e.Get("custom", true) ? true : false
                , off: e.Get("off", false) ? true : false, fav: e.Get("fav", false) ? true : false, sendNow: e.Has("sendNow") ? (e["sendNow"] ? true : false) : -1
                , ocat: String(e.Get("ocat", "")), otrig: String(e.Get("otrig", ""))})
        }
        return out
    }

    static Import(list, replace) {
        section := list.HasProp("section") ? list.section : ""
        if (this.Scoped() && section != this.sec) || (section != "" && !list.Length)
            return false
        items := []
        if replace && section != "Избранное" {
            seen := Map(), reserved := Map()
            for it in TrgStore.All {
                if it.off || (TrgStore.IsVisible(it) && (section = "" || it.cat = section))
                    continue
                reserved[StrLower(it.trig)] := it.cat
                if it.alt != ""
                    reserved[StrLower(it.alt)] := it.cat
            }
            for e in list {
                if e.off
                    continue
                key := StrLower(e.trig), alt := StrLower(ConvLayout(e.trig))
                other := reserved.Get(key, reserved.Get(alt, ""))
                if other != "" {
                    Toast("Триггер " e.trig " уже есть в разделе «" other "». Замена отменена", 3500)
                    return false
                }
                if seen.Has(key) || (alt != "" && seen.Has(alt)) {
                    Toast("Повторяющийся триггер: " e.trig, 3000)
                    return false
                }
                seen[key] := true
                if alt != ""
                    seen[alt] := true
            }
            items := TrgStore.All.Clone()
            for key, it in TrgStore.Hidden
                items.Push(it)
        }
        result := TrgStore.Change(items, () => this.ImportItems(list, replace, section), true)
        if !result
            return false
        Settings.HsRefresh()
        this.ClearSelection()
        this.Refresh()
        return result
    }

    static ImportItems(list, replace, section) {
        added := 0, upd := 0, skip := 0
        if section = "Избранное" {
            favorites := replace ? Map() : Cfg.Favs.Clone()
            for e in list {
                key := e.cat "|" e.trig
                found := false
                for it in TrgStore.All {
                    if (it.cat "|" it.trig) == key {
                        favorites[key] := true
                        found := true
                        upd += 1
                        break
                    }
                }
                if !found {
                    if TrgStore.Find(e.trig) {
                        if replace {
                            Toast("Конфликт триггера " e.trig ". Избранное не изменено", 3500)
                            return false
                        }
                        skip += 1
                        continue
                    }
                    TrgStore.NewCustom(e.cat, e.trig, e.txt, e.female, e.sendNow, e.off)
                    favorites[key] := true
                    added += 1
                }
            }
            Cfg.Favs := favorites
        } else if replace
            this.ImportReplace(list, section, &added, &upd)
        else
            this.ImportMerge(list, &added, &skip)
        return [added, upd, skip]
    }

    static ImportMerge(list, &added, &skip) {
        for e in list {
            if TrgStore.Find(e.trig) {
                skip += 1
                continue
            }
            it := TrgStore.NewCustom(e.cat, e.trig, e.txt, e.female, e.sendNow)
            if e.off
                TrgStore.SetOff(it, true)
            if e.fav
                Cfg.Favs[e.cat "|" e.trig] := true
            added += 1
        }
    }

    static ImportReplace(list, section, &added, &upd) {
        for it in TrgStore.All.Clone() {
            if section != "" && it.cat != section
                continue
            if Cfg.IsFav(it)
                Cfg.Favs.Delete(it.cat "|" it.trig)
            if it.custom
                TrgStore.Remove(it)
        }
        if section = ""
            Cfg.Favs := Map()
        built := Map()
        for it in TrgStore.VisibleItems() {
            if section = "" || it.cat = section
                built[it.o.cat "|" it.o.trig] := it
        }
        used := Map()
        for e in list {
            key := (e.ocat != "" ? e.ocat : e.cat) "|" (e.otrig != "" ? e.otrig : e.trig)
            if !e.custom && !built.Has(key) && TrgStore.Hidden.Has(key) && (section = "" || TrgStore.Hidden[key].cat = section)
                built[key] := TrgStore.RestoreDeleted(key)
            it := (!e.custom && built.Has(key) && !used.Has(key)) ? built[key] : 0
            if it {
                used[key] := true
                if it.live && InStr(e.txt, "+ Enter +")
                    e.txt := it.txt
                if e.cat != it.cat || e.trig != it.trig || e.female != it.female || ((!it.fn || it.live) && e.txt != it.txt) || (e.sendNow != -1 && e.sendNow != it.sendNow)
                    TrgStore.Apply(it, e.cat, e.trig, e.txt, e.female, e.sendNow)
                TrgStore.SetOff(it, e.off)
                upd += 1
                if e.fav
                    Cfg.Favs[it.cat "|" it.trig] := true
            } else {
                ni := TrgStore.NewCustom(e.cat, e.trig, e.txt, e.female, e.sendNow)
                if e.off
                    TrgStore.SetOff(ni, true)
                if e.fav
                    Cfg.Favs[e.cat "|" e.trig] := true
                added += 1
            }
        }
        for key, it in built {
            if !used.Has(key) && !it.off
                TrgStore.SetOff(it, true)
        }
    }
}

class TrgPrompt {
    static g := 0, field := 0, action := 0

    static NewSection(items) {
        this.Open("Новый раздел", "Название раздела", "Создать и перенести", "plus", (name) => TrgPage.MoveTo(items, name), true)
    }

    static owner := 0, cancel := 0

    static Open(title, message, caption, icon, action, input := false, owner := 0, cancel := 0) {
        if this.g
            return
        this.owner := owner ? owner : Settings.g
        this.cancel := cancel
        g := Gui("-Caption +Border +Owner" this.owner.Hwnd)
        this.g := g, this.action := action
        g.BackColor := UI.BG
        g.MarginX := 0, g.MarginY := 0
        W := (message is Array && message.Length && message[1] is Array) ? 620 : 540
        y := 80
        for section in (message is Array ? message : [message]) {
            if section is Array {
                UI.Font_(g, "s10 bold", Th.s.hi)
                heading := g.AddText("x26 y" y " w146 +Wrap Background" Th.s.card, section[1])
                UI.Font_(g, "s10 norm", Th.s.dim)
                body := g.AddText("x182 y" y " w" (W - 208) " +Wrap +0x80 Background" Th.s.card, section[2])
                heading.GetPos(, , , &hh)
                body.GetPos(, , , &bh)
                y += Max(hh, bh) + 10
                continue
            }
            if message is Array {
                parts := StrSplit(section, "`n", , 2)
                UI.Font_(g, "s12 bold", Th.s.hi)
                heading := g.AddText("x26 y" y " w488 Background" Th.s.card, parts[1])
                heading.GetPos(, , , &hh)
                y += hh + 6
                section := parts[2]
            }
            UI.Font_(g, "s10 norm", Th.s.dim)
            body := g.AddText("x26 y" y " w488 +Wrap +0x80 Background" Th.s.card, section)
            body.GetPos(, , , &bh)
            y += bh + 18
        }
        H := y + (input ? 54 : 0) + 66
        card := g.AddText(Format("x12 y12 w{} h{} +0xE", W - 24, H - 24))
        Gfx.SetImage(card, Gfx.CardBitmap(W - 24, H - 24, "", ""))
        UI.ToBack(card)
        badge := g.AddText("x26 y26 w40 h40 +0xE")
        Gfx.SetImage(badge, Gfx.DialogBadgeBitmap(40, 40, icon))
        UI.Label(g, 78, 28, 390, 36, title, Th.s.hi, "s14 bold", Th.s.card)
        UI.Btn(g, W - 54, 28, 28, 28, "", () => this.Close(), "ghost", Th.c.card, "close")
        if input {
            this.field := UI.Input(g, 26, y, 488, 38, "", "Limit40", false, Th.c.card).edit
            y += 54
            HotIf(HotCond("trgPromptInput", (*) => TrgPrompt.field && WinActive("ahk_id " TrgPrompt.g.Hwnd)))
            Hotkey("Enter", (*) => TrgPrompt.Accept(), "On")
            Hotkey("NumpadEnter", (*) => TrgPrompt.Accept(), "On")
            HotIf()
        }
        if action {
            UI.Btn(g, 26, y, 192, 40, "Отмена", () => this.Close(), "g", Th.c.card)
            UI.Btn(g, 226, y, 288, 40, caption, () => this.Accept(), (icon = "trash" || icon = "power") ? "d" : "p", Th.c.card)
        } else
            UI.Btn(g, 26, y, W - 52, 40, caption, () => this.Close(), "p", Th.c.card)
        UI.ApplyZ(g)
        UI.ShowDialog(this, W, H, 0, this.owner)
        if input
            this.field.Focus()
    }

    static Accept() {
        if !this.g
            return
        args := []
        if this.field {
            name := Trim(this.field.Value)
            if name = "" || name = "*" || name = "Избранное" || name = "Транслиты" || InStr(name, "|") || StrLen(name) > 40 {
                Toast("Недопустимое название раздела")
                this.field.Focus()
                return
            }
            args.Push(name)
        }
        this.Finish(this.action, args)
    }

    static Close() => this.Finish(this.cancel, [])

    static Finish(fn := 0, args := 0) {
        if !this.g
            return
        g := this.g
        owner := this.owner
        this.field := 0, this.g := 0, this.action := 0, this.owner := 0, this.cancel := 0
        ; Let the button event return before releasing the dialog's callbacks.
        SetTimer(() => TrgPrompt.Complete(g, owner, fn, args), -1)
    }

    static Complete(g, owner, fn, args) {
        UI.CloseDialog(g, true, owner)
        if fn
            fn(args*)
    }
}

class CatMenu {
    static W := 236, ROW_H := 36, PAD := 8, SEP_H := 11
    static g := 0, owner := 0, rows := [], items := [], sel := 0
    static visible := false, lastClose := 0, inited := false

    static IsActive() => this.visible && this.g && WinActive("ahk_id " this.g.Hwnd)

    static Init() {
        if this.inited
            return
        this.inited := true
        HotIf(HotCond("catMenuKeys", (*) => CatMenu.IsActive()))
        Hotkey("Up", (*) => MoveMenuSelection(CatMenu, -1), "On")
        Hotkey("Down", (*) => MoveMenuSelection(CatMenu, 1), "On")
        Hotkey("Enter", (*) => CatMenu.Pick(CatMenu.sel), "On")
        Hotkey("NumpadEnter", (*) => CatMenu.Pick(CatMenu.sel), "On")
        Hotkey("Escape", (*) => CatMenu.Hide(), "On")
        HotIf()
    }

    static Show(owner, ctl, items, width := 0, followup := false) {
        if this.visible {
            this.Hide()
            return
        }
        if !followup && A_TickCount - this.lastClose < 250
            return
        this.Init()
        this.owner := owner
        this.items := items
        sc := A_ScreenDPI / 96
        W := width ? width : this.W
        n := items.Length
        sep := 0
        for it in items {
            if it.HasOwnProp("sep") && it.sep
                sep += 1
        }
        ControlGetPos(&cx, &cy, &cw, &ch, ctl.Hwnd)
        pt := Buffer(8, 0)
        NumPut("Int", cx + cw, pt, 0)
        NumPut("Int", cy + ch + Round(4 * sc), pt, 4)
        DllCall("ClientToScreen", "Ptr", owner.Hwnd, "Ptr", pt)
        ax := NumGet(pt, 0, "Int") - Round(W * sc)
        ay := NumGet(pt, 4, "Int")

        availH := 600, above := false
        centerX := ax + Round(W * sc / 2)
        centerY := ay - ch // 2 - Round(4 * sc)
        topEdge := ay - ch - 2 * Round(4 * sc)
        loop MonitorGetCount() {
            MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
            if centerX >= l && centerX < r && centerY >= t && centerY < b {
                availH := (b - ay - 12) / sc
                spaceAbove := (topEdge - t - 12) / sc
                if availH < this.PAD * 2 + n * this.ROW_H + sep * this.SEP_H && spaceAbove > availH {
                    above := true
                    availH := spaceAbove
                }
                ax := Max(l + 6, Min(ax, r - Round(W * sc) - 6))
                break
            }
        }
        rowH := Min(this.ROW_H, Floor((availH - this.PAD * 2 - sep * this.SEP_H) / n))
        rowH := Max(rowH, 26)
        totalH := this.PAD * 2 + n * rowH + sep * this.SEP_H
        if above
            ay := topEdge - Round(totalH * sc)

        g := Gui("+AlwaysOnTop -Caption +Border +ToolWindow +Owner" owner.Hwnd)
        g.BackColor := UI.SIDEBG
        g.MarginX := 0, g.MarginY := 0
        this.rows := []
        y := this.PAD
        for i, it in items {
            if it.HasOwnProp("sep") && it.sep {
                g.Add("Text", Format("x16 y{} w{} h1 Background{}", y + 5, W - 32, Th.s.line0), "")
                y += this.SEP_H
            }
            r := g.Add("Text", Format("x8 y{} w{} h{} +0xE +0x100", y, W - 16, rowH - 2), "")
            r.OnEvent("Click", CatMenu.Pick.Bind(CatMenu, i))
            r.OnEvent("DoubleClick", CatMenu.Pick.Bind(CatMenu, i))
            this.rows.Push(r)
            Hover.Add(r, MenuHover.Bind(this, i))
            y += rowH
        }
        this.g := g
        this.sel := 0
        for i, it in items {
            if it.on {
                this.sel := i
                break
            }
        }
        loop n
            this.Paint(A_Index)
        UI.Frame(g)
        g.OnEvent("Escape", (*) => CatMenu.Hide())
        this.visible := true
        Motion.Open(g)
        g.Show("x" ax " y" ay " w" W " h" totalH)
        Hover.Start(g)
        SetTimer(CloseInactive.Bind(this, g), -300)
    }

    static Paint(i) {
        try {
            it := this.items[i]
            r := this.rows[i]
            r.GetPos(, , &pw, &ph)
            Gfx.SetImage(r, Gfx.PopRowBitmap(pw, ph, it.ic, it.tx, "", false, it.on, i = this.sel))
        }
    }

    static Select(i) {
        if i = this.sel
            return
        old := this.sel
        this.sel := i
        if old
            this.Paint(old)
        if i
            this.Paint(i)
    }

    static Pick(i, *) {
        if i < 1 || i > this.items.Length
            return
        if !this.visible
            return
        g := this.g
        fn := this.items[i].fn
        SetTimer(() => CatMenu.Dispatch(g, fn), -1)
    }

    static Dispatch(g, fn) {
        if !this.visible || this.g != g
            return
        owner := this.owner
        this.Hide(false)
        try WinActivate("ahk_id " owner.Hwnd)
        fn()
    }

    static Hide(refocus := true) {
        if !this.visible
            return
        this.visible := false
        this.lastClose := A_TickCount
        this.items := [], this.rows := []
        g := this.g
        this.g := 0
        if g {
            Hover.Stop(g)
            Hover.RemoveGui(g)
            UI.Forget(g, false)
            try Motion.Close(g)
        }
        if refocus && this.owner {
            try WinActivate("ahk_id " this.owner.Hwnd)
        }
    }
}

class TrgDlg {
    static g := 0, mode := "new", it := 0, f := Map(), catBtn := 0, catv := "", cap := 0, fav := 0, sendNow := 0, altLabel := 0
    static catGui := 0, catEdit := 0, catKeysInit := false
    static bDel := 0, confirm := false, cfTimer := 0, lastClick := 0, genderBtn := 0
    static viewGender := 1, maleText := "", femaleText := "", maleDirty := false, femaleDirty := false, switching := false

    static Open(mode, it := 0, cat := "") {
        this.Close(false)
        S := Settings
        isNew := (mode = "new")
        this.mode := mode
        this.it := it
        this.confirm := false
        this.viewGender := Cfg.Gender
        this.maleText := isNew ? "" : it.txt
        this.femaleText := isNew ? "" : (it.female != "" ? it.female : GenderDraft(it.txt, 2))
        this.maleDirty := !isNew
        this.femaleDirty := !isNew && it.female != ""
        g := Gui("-Caption +Border +Owner" S.g.Hwnd)
        g.BackColor := Th.s.card
        g.MarginX := 0, g.MarginY := 0
        W := 430
        H := 490
        this.g := g
        UI.Label(g, 24, 18, 320, 34, isNew ? "Новый триггер" : "Изменить триггер", Th.s.hi, "s14 bold", Th.s.card)
        UI.Btn(g, W - 52, 20, 28, 28, "", () => TrgDlg.Close(), "ghost", Th.c.card, "close")

        UI.Label(g, 24, 68, 160, 20, "Триггер", Th.s.dim, "s10 norm", Th.s.card)
        e1 := UI.Input(g, 24, 92, 182, 38, isNew ? "" : it.trig, "", false, Th.c.card)
        e1.edit.Move(, , 84)
        this.f["trig"] := e1.edit
        UI.Font_(g, "s9 norm", Th.s.dim)
        this.altLabel := g.Add("Text", "x126 y98 w68 h26 Right +0x200 +0x100 Background" UI.FIELD, "")
        this.altLabel.OnEvent("Click", (*) => e1.edit.Focus())
        UI.ToFront(this.altLabel)
        e1.edit.OnEvent("Change", (*) => TrgDlg.UpdateAlt())
        this.UpdateAlt()
        SendMessage(0x1501, 1, StrPtr(".например"), e1.edit)

        UI.Label(g, 224, 68, 160, 20, "Раздел", Th.s.dim, "s10 norm", Th.s.card)
        this.catv := isNew ? cat : it.cat
        this.catBtn := UI.Btn(g, 224, 92, 182, 38, this.catv != "" ? this.catv : "Выбери раздел"
            , () => TrgDlg.PickCat(), "sel", Th.c.card, this.catv != "" ? "" : "ph")

        UI.Label(g, 24, 146, 200, 20, "Полный текст", Th.s.dim, "s10 norm", Th.s.card)
        e2 := UI.Input(g, 24, 168, 382, 124, this.viewGender = 2 ? this.femaleText : this.maleText, "Multi +VScroll", true, Th.c.card)
        UI.Dark(e2.edit)
        if !isNew && it.fn && !it.live
            e2.edit.Opt("+ReadOnly")
        this.f["txt"] := e2.edit
        e2.edit.OnEvent("Change", (*) => TrgDlg.TextChanged())
        this.cap := UI.Label(g, 24, 298, 382, 20, "", Th.s.dim, "s9 norm", Th.s.card)

        this.fav := UI.Toggle(g, 24, 326, 182, 36, "Добавить в избранное", !isNew && Cfg.IsFav(it), Th.c.card)
        UI.TogStyle[this.fav.Hwnd] := "check"
        UI.TogDraw(this.fav)
        if isNew || !it.fn
            this.genderBtn := UI.Btn(g, 216, 326, 190, 36, this.viewGender = 1 ? "В женском роде" : "В мужском роде"
                , () => TrgDlg.SwitchGender(), "g", Th.c.card)
        else
            this.genderBtn := 0
        this.sendNow := UI.Toggle(g, 24, 370, 182, 36, "Отправить сразу", !isNew && it.sendNow, Th.c.card)
        UI.TogStyle[this.sendNow.Hwnd] := "check"
        UI.TogDraw(this.sendNow)

        main := isNew ? "Создать триггер" : (it.off ? "Включить" : "Сохранить")
        btns := [[main, () => TrgDlg.Submit(), "p"], ["Отмена", () => TrgDlg.Close(), "g"]]
        if !isNew {
            if !it.custom && (it.edited || it.female != "")
                btns.Push(["Сбросить", () => TrgDlg.Act("reset"), "g"])
            if !it.custom && !it.off
                btns.Push(["Отключить", () => TrgDlg.Act("off"), "g"])
            if it.custom
                btns.Push(["Удалить", () => TrgDlg.Act("del"), "g"])
        }
        gap := 8
        bw := Floor((382 - gap * (btns.Length - 1)) / btns.Length)
        for i, d in btns {
            b := UI.Btn(g, 24 + (i - 1) * (bw + gap), 430, bw, 40, d[1], d[2], d[3], Th.c.card)
            if d[1] = "Удалить" {
                this.bDel := b
                this.cfTimer := () => TrgDlg.ConfirmOff()
            }
        }
        this.Count()
        UI.ApplyZ(g)
        UI.ShowDialog(this, W, H)
        (isNew ? e1.edit : e2.edit).Focus()
    }

    static PickCat() {
        items := []
        for c in TrgStore.Cats() {
            if c != "Избранное"
                items.Push({tx: c, ic: HsCatIcon(c), on: (c = this.catv), fn: TrgDlg.SetCat.Bind(TrgDlg, c)})
        }
        items.Push({tx: "Новый раздел…", ic: "plus", on: false, sep: true, fn: (*) => TrgDlg.NewCat()})
        CatMenu.Show(this.g, this.catBtn, items)
    }

    static SetCat(n) {
        this.catv := n
        UI.BtnSet(this.catBtn, n, "", "sel")
    }

    static NewCat() {
        if this.catGui
            return
        if !this.catKeysInit {
            this.catKeysInit := true
            HotIf(HotCond("newCatKeys", (*) => TrgDlg.catGui && WinActive("ahk_id " TrgDlg.catGui.Hwnd)))
            Hotkey("Enter", (*) => TrgDlg.SaveCat(), "On")
            Hotkey("NumpadEnter", (*) => TrgDlg.SaveCat(), "On")
            HotIf()
        }
        parent := this.g
        g := Gui("-Caption +Border +Owner" parent.Hwnd)
        g.BackColor := UI.BG
        g.MarginX := 0, g.MarginY := 0
        W := 360, H := 216
        this.catGui := g
        card := g.Add("Text", Format("x12 y12 w{} h{} +0xE", W - 24, H - 24), "")
        Gfx.SetImage(card, Gfx.CardBitmap(W - 24, H - 24, "", ""))
        UI.ToBack(card)
        badge := g.Add("Text", "x24 y22 w36 h36 +0xE", "")
        Gfx.SetImage(badge, Gfx.DialogBadgeBitmap(36, 36, "plus"))
        UI.Label(g, 68, 20, 230, 34, "Новый раздел", Th.s.hi, "s14 bold", Th.s.card)
        UI.Btn(g, W - 52, 22, 28, 28, "", () => TrgDlg.CloseCat(), "ghost", Th.c.card, "close")
        UI.Label(g, 24, 73, 300, 20, "Название раздела", Th.s.dim, "s10 norm", Th.s.card)
        field := UI.Input(g, 24, 97, 312, 38, "", "", false, Th.c.card)
        this.catEdit := field.edit
        UI.Btn(g, 24, 156, 148, 38, "Создать", () => TrgDlg.SaveCat(), "p", Th.c.card)
        UI.Btn(g, 180, 156, 156, 38, "Отмена", () => TrgDlg.CloseCat(), "g", Th.c.card)
        UI.ApplyZ(g)
        UI.Frame(g)
        g.OnEvent("Escape", (*) => TrgDlg.CloseCat())
        g.OnEvent("Close", (*) => TrgDlg.CloseCat())
        Hover.Start(g)
        WinGetPos(&sx, &sy, &sw, &sh, "ahk_id " parent.Hwnd)
        sc := A_ScreenDPI / 96
        parent.Opt("+Disabled")
        Motion.Open(g)
        g.Show(Format("w{} h{} x{} y{}", W, H, sx + Round((sw - W * sc) / 2), sy + Round((sh - H * sc) / 2)))
        field.edit.Focus()
    }

    static SaveCat() {
        name := Trim(this.catEdit.Value)
        if name = "" {
            Toast("Введите название раздела")
            this.catEdit.Focus()
            return
        }
        this.CloseCat()
        this.SetCat(name)
    }

    static CloseCat(refocus := true) {
        if !this.catGui
            return
        g := this.catGui
        this.catGui := 0
        this.catEdit := 0
        Hover.Stop(g)
        Hover.RemoveGui(g)
        UI.Forget(g)
        try this.g.Opt("-Disabled")
        g.Destroy()
        if refocus && this.g
            try WinActivate("ahk_id " this.g.Hwnd)
    }

    static Count() {
        n := StrLen(this.f["txt"].Value)
        this.cap.Text := "Длина " n " " Plural(n, "символ", "символа", "символов") " · Раскладка определяется автоматически"
    }

    static UpdateAlt() {
        trig := Trim(this.f["trig"].Value)
        alt := trig = "" ? "" : ConvLayout(trig)
        this.altLabel.Text := alt = trig ? "" : alt
    }

    static TextChanged() {
        if this.switching
            return
        if this.viewGender = 1 {
            this.maleText := this.f["txt"].Value
            this.maleDirty := true
        } else {
            this.femaleText := this.f["txt"].Value
            this.femaleDirty := true
        }
        this.Count()
    }

    static SwitchGender() {
        next := 3 - this.viewGender
        if next = 2 && !this.femaleDirty
            this.femaleText := GenderDraft(this.maleText, 2)
        if next = 1 && !this.maleDirty
            this.maleText := GenderDraft(this.femaleText, 1)
        this.viewGender := next
        this.switching := true
        this.f["txt"].Value := next = 2 ? this.femaleText : this.maleText
        this.switching := false
        UI.BtnSet(this.genderBtn, next = 1 ? "В женском роде" : "В мужском роде", "", next != Cfg.Gender ? "p" : "g")
        this.Count()
    }

    static Close(refocus := true) {
        if !this.g
            return
        this.CloseCat(false)
        CatMenu.Hide(false)
        g := this.g
        this.g := 0
        this.bDel := 0
        this.altLabel := 0
        UI.CloseDialog(g, refocus)
    }

    static Collect(it) {
        trig := Trim(this.f["trig"].Value)
        txt := RegExReplace(this.maleText, "\R+", " ")
        female := this.femaleDirty ? RegExReplace(this.femaleText, "\R+", " ") : ""
        if this.viewGender = 2 && this.femaleDirty && !this.maleDirty
            txt := GenderDraft(female, 1)
        cat := Trim(this.catv)
        problem := TrgStore.FieldError(cat, trig, txt, female, this.femaleDirty, it && it.fn && !it.live)
        if problem != "" {
            Toast(problem)
            return 0
        }
        c := TrgStore.Find(trig, it ? it.uid : 0)
        if c {
            Toast("Триггер уже занят (" c.cat ")")
            return 0
        }
        return {cat: cat, trig: trig, txt: txt, female: female}
    }

    static Submit() {
        if A_TickCount - this.lastClick < 450
            return
        this.lastClick := A_TickCount
        it := this.it
        if this.mode = "new" {
            o := this.Collect(0)
            if !o
                return
            ni := TrgStore.AddNew(o.cat, o.trig, o.txt, o.female, UI.TogGet(this.sendNow))
            if !ni
                return
            if UI.TogGet(this.fav) && !Cfg.IsFav(ni) && !Cfg.ToggleFav(ni)
                return this.Finish("Триггер создан, но избранное не сохранено")
            Cfg.PushRecent(ni)
            this.Finish("Триггер создан")
            return
        }
        o := this.Collect(it)
        if !o
            return
        if !TrgStore.Apply(it, o.cat, o.trig, o.txt, o.female, UI.TogGet(this.sendNow), true)
            return
        if !!UI.TogGet(this.fav) != Cfg.IsFav(it) && !Cfg.ToggleFav(it)
            return this.Finish("Триггер изменён, но избранное не сохранено")
        Cfg.PushRecent(it)
        this.Finish("Сохранено")
    }

    static Act(kind) {
        it := this.it
        switch kind {
        case "reset":
            if TrgStore.Reset(it)
                this.Finish("Сброшено")
        case "off":
            if TrgStore.SetOff(it, true)
                this.Finish("Отключено")
        case "del":
            if !this.confirm {
                this.confirm := true
                UI.BtnSet(this.bDel, "Точно?", "", "d")
                SetTimer(this.cfTimer, -2500)
                return
            }
            if TrgStore.Remove(it)
                this.Finish("Триггер удалён")
        }
    }

    static ConfirmOff() {
        if this.confirm && this.g && this.bDel {
            this.confirm := false
            UI.BtnSet(this.bDel, "Удалить", "", "g")
        }
    }

    static Finish(msg) {
        this.Close()
        Settings.HsRefresh()
        TrgPage.Refresh(true)
        Toast(msg)
    }
}

class TrgCfg {
    static g := 0, drop := 0, row := 0, rRep := 0, bGo := 0
    static file := "", cnt := 0, data := 0, hot := false, sure := false, lastClick := 0

    static Open() {
        this.Close(false)
        S := Settings
        this.file := ""
        this.cnt := 0
        this.data := 0
        this.sure := false
        g := Gui("-Caption +Border +E0x10 +Owner" S.g.Hwnd)
        g.BackColor := Th.s.card
        g.MarginX := 0, g.MarginY := 0
        W := 430
        H := 424
        this.g := g
        this.section := TrgPage.sec
        UI.Label(g, 24, 18, 320, 34, TrgPage.Scoped() ? "Импорт · " TrgPage.Short(this.section) : "Загрузить конфиг", Th.s.hi, "s14 bold", Th.s.card)
        UI.Btn(g, W - 52, 20, 28, 28, "", () => TrgCfg.Close(), "ghost", Th.c.card, "close")

        d := g.Add("Text", "x24 y68 w382 h104 +0xE +0x100", "")
        d.OnEvent("Click", (*) => TrgCfg.Pick())
        d.OnEvent("DoubleClick", (*) => TrgCfg.Pick())
        Hover.Add(d, (hot) => TrgCfg.DropHover(hot))
        this.drop := d
        r := g.Add("Text", "x24 y184 w382 h46 +0xE", "")
        this.row := r
        this.DropDraw()

        UI.Label(g, 24, 244, 300, 18, "Режим загрузки", Th.s.dim, "s9 bold", Th.s.card)
        grp := []
        UI.Radio(g, 24, 266, 382, 44, "Добавить к существующим", true, grp, "radio", Th.c.card)
        label := this.section = "Избранное" ? "Заменить избранное" : (TrgPage.Scoped() ? "Заменить триггеры раздела" : "Заменить все триггеры")
        this.rRep := UI.Radio(g, 24, 314, 382, 44, label, false, grp, "radio", Th.c.card)
        this.bGo := UI.Btn(g, 24, 372, 150, 40, "Загрузить", () => TrgCfg.Go(), "p", Th.c.card)
        UI.Btn(g, 184, 372, 96, 40, "Отмена", () => TrgCfg.Close(), "g", Th.c.card)

        UI.ApplyZ(g)
        g.OnEvent("DropFiles", (gui, ctl, files, x, y) => TrgCfg.Got(files[1]))
        UI.ShowDialog(this, W, H)
        this.row.Visible := false
    }

    static Close(refocus := true) {
        if !this.g
            return
        g := this.g
        this.g := 0
        UI.CloseDialog(g, refocus)
    }

    static DropHover(hot) {
        this.hot := hot ? true : false
        this.DropDraw()
    }

    static DropDraw() {
        if !this.g
            return
        this.drop.GetPos(, , &pw, &ph)
        Gfx.SetImage(this.drop, Gfx.DropBitmap(pw, ph, this.hot, "", 0))
        if this.file != "" {
            this.row.GetPos(, , &rw, &rh)
            Gfx.SetImage(this.row, Gfx.DropBitmap(rw, rh, false, this.file, this.cnt))
        }
    }

    static Pick() {
        this.g.Opt("+OwnDialogs")
        f := FileSelect(1, A_Desktop, "Выбери конфиг триггеров", "Конфиг (*.json)")
        if f != ""
            this.Got(f)
    }

    static Got(path) {
        this.data := 0
        this.file := ""
        this.row.Visible := false
        this.sure := false
        try {
            list := TrgPage.ParseConfig(path)
        } catch as e {
            Toast("Не удалось прочитать конфиг: " e.Message, 3000)
            return
        }
        if list.Length = 0 {
            Toast(TrgPage.Scoped() ? "В файле нет триггеров раздела «" this.section "»" : "В файле нет триггеров")
            return
        }
        SplitPath(path, &name)
        this.data := list
        UI.TogTxt[this.rRep.Hwnd] := list.section = "Избранное" ? "Заменить избранное" : (list.section != "" ? "Заменить раздел «" TrgPage.Short(list.section) "»" : "Заменить все триггеры")
        UI.TogDraw(this.rRep)
        UI.BtnSet(this.bGo, "Загрузить", "", "p")
        this.file := name
        this.cnt := list.Length
        this.sure := false
        this.row.Visible := true
        this.DropDraw()
    }

    static Go() {
        if A_TickCount - this.lastClick < 450
            return
        this.lastClick := A_TickCount
        if !this.data {
            Toast("Сначала выбери файл конфига")
            return
        }
        rep := UI.TogGet(this.rRep) ? true : false
        if rep && !this.sure {
            this.sure := true
            UI.BtnSet(this.bGo, "Точно заменить?", "", "d")
            return
        }
        if this.section != TrgPage.sec
            return Toast("Раздел изменился. Откройте импорт заново")
        section := this.data.section
        res := TrgPage.Import(this.data, rep)
        if !res
            return
        this.Close()
        if section = "Избранное"
            Toast("В избранном: " Cfg.Favs.Count " · пропущено: " res[3])
        else if rep
            Toast("Заменено: " res[2] " готовых, " res[1] " своих")
        else
            Toast("Добавлено: " res[1] (res[3] ? " · пропущено (уже есть): " res[3] : ""))
    }
}

class BindDlg {
    static g := 0, cv := 0, st := 0, off := 0, hot := 0, hotKind := ""
    static name := 0, cmd := 0, mode := 0, saveBtn := 0, sel := 0

    static Open() {
        if this.g
            this.Close()
        g := Gui("-Caption +Border +Owner" Settings.g.Hwnd)
        g.BackColor := Th.s.card
        g.MarginX := 0, g.MarginY := 0
        this.g := g
        this.sel := 0, this.off := 0, this.hot := 0, this.hotKind := ""
        UI.Label(g, 24, 18, 410, 32, "Изменить бинды", Th.s.hi, "s14 bold", Th.s.card)
        UI.Btn(g, 488, 20, 28, 28, "", () => BindDlg.Close(), "ghost", Th.c.card, "close")
        this.cv := g.Add("Text", "x24 y65 w492 h215 +0xE +0x100", "")
        this.cv.OnEvent("Click", (*) => BindDlg.Click())
        this.cv.OnEvent("DoubleClick", (*) => BindDlg.Click())
        Hover.Add(this.cv, (hot) => BindDlg.CvHover(hot), true)
        UI.Label(g, 24, 291, 200, 19, "Действие", Th.s.dim, "s9 bold", Th.s.card)
        UI.Label(g, 24, 360, 200, 19, "Команда чата", Th.s.dim, "s9 bold", Th.s.card)
        this.name := UI.Input(g, 24, 314, 492, 36, "", "", false, Th.c.card).edit
        this.cmd := UI.Input(g, 24, 383, 492, 36, "", "", false, Th.c.card).edit
        UI.Label(g, 24, 429, 200, 19, "Отправка", Th.s.dim, "s9 bold", Th.s.card)
        this.mode := UI.Seg(g, 24, 450, 492, 30, ["Отправить сразу", "Оставить в чате"], 1, Th.c.card)
        UI.Btn(g, 24, 490, 110, 36, "Новый", () => BindDlg.New(), "g", Th.c.card, "plus")
        UI.Btn(g, 142, 490, 150, 36, "Показать все", () => BindDlg.ShowAll(), "g", Th.c.card)
        this.saveBtn := UI.Btn(g, 376, 490, 140, 36, "Сохранить", () => BindDlg.Save(), "p", Th.c.card, "save")
        this.Refresh()
        UI.ApplyZ(g)
        UI.ShowDialog(this, 540, 540)
    }

    static Refresh() {
        this.sel := Min(this.sel, ChatBinds.items.Length)
        if this.sel
            this.Select(this.sel)
        else
            this.New()
        this.Draw()
    }

    static Draw() {
        if !this.g
            return
        this.cv.GetPos(, , &w, &h)
        st := {rows: ChatBinds.items, off: this.off, hot: this.hot, hotKind: this.hotKind, sel: this.sel}
        hb := Gfx.BindListBitmap(w, h, st)
        this.off := st.off
        this.st := st
        Gfx.SetImage(this.cv, hb)
    }

    static At() {
        if !this.st
            return [0, ""]
        p := UI.CursorIn(this.cv)
        for i, r in this.st.hides {
            if r && p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, "hide"]
        }
        for i, r in this.st.dels {
            if r && p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, "del"]
        }
        for i, r in this.st.rects {
            if p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, ""]
        }
        return [0, ""]
    }

    static CvHover(hot) {
        if hot
            this.Tick()
        else {
            this.hot := 0, this.hotKind := ""
            this.Draw()
        }
    }

    static Tick() {
        a := this.At()
        if a[1] = this.hot && a[2] = this.hotKind
            return
        this.hot := a[1], this.hotKind := a[2]
        this.Draw()
    }

    static Click() {
        a := this.At()
        if !a[1]
            return
        if a[2] = "hide"
            this.ToggleHide(a[1])
        else if a[2] = "del"
            this.Delete(a[1])
        else
            this.Select(a[1])
    }

    static ToggleHide(i) {
        d := ChatBinds.items[i]
        d.hide := !d.hide
        if d.hide
            d.key := ""
        ChatBinds.Save()
        Settings.BindRefresh()
        this.Draw()
    }

    static ShowAll() {
        for d in ChatBinds.items
            d.hide := false
        ChatBinds.Save()
        Settings.BindRefresh()
        this.Draw()
    }

    static Select(i) {
        if !ChatBinds.items.Has(i)
            return
        this.sel := i
        d := ChatBinds.items[i]
        this.name.Value := d.name
        this.cmd.Value := d.cmd
        this.name.Enabled := !d.builtIn
        this.cmd.Enabled := !d.builtIn
        UI.SegSet(this.mode, d.sendNow ? 1 : 2)
        this.mode.Enabled := !d.builtIn
        this.saveBtn.Enabled := !d.builtIn
        this.Draw()
    }

    static New() {
        this.sel := 0
        this.name.Value := ""
        this.cmd.Value := ""
        this.name.Enabled := true
        this.cmd.Enabled := true
        UI.SegSet(this.mode, 1)
        this.mode.Enabled := true
        this.saveBtn.Enabled := true
        this.Draw()
        this.name.Focus()
    }

    static Save() {
        if this.sel && ChatBinds.items[this.sel].builtIn
            return
        sendNow := UI.SegGet(this.mode) = 1
        name := Trim(RegExReplace(this.name.Value, "\R+", " "))
        cmd := Trim(RegExReplace(this.cmd.Value, "\R+", " "))
        if name = "" || cmd = "" || SubStr(cmd, 1, 1) != "/" {
            Toast("Укажите действие и команду, начинающуюся с /")
            return
        }
        if StrLen(name) > 80 || StrLen(cmd) > 120 {
            Toast("Название или команда слишком длинные")
            return
        }
        if this.sel
            ChatBinds.items[this.sel] := {name: name, cmd: cmd, key: ChatBinds.items[this.sel].key
                , builtIn: false, sendNow: sendNow, hide: ChatBinds.items[this.sel].hide}
        else {
            if ChatBinds.items.Length >= 100 {
                Toast("Максимум 100 биндов")
                return
            }
            ChatBinds.items.Push({name: name, cmd: cmd, key: "", builtIn: false, sendNow: sendNow, hide: false})
            this.sel := ChatBinds.items.Length
            this.off := 1000000
        }
        if !ChatBinds.Save() {
            if !ChatBinds.items.Has(this.sel)
                this.sel := 0
            return
        }
        Settings.BindRefresh()
        this.Refresh()
    }

    static Delete(i) {
        if !ChatBinds.items.Has(i)
            return
        if ChatBinds.items[i].builtIn {
            Toast("Встроенный бинд нельзя удалить")
            return
        }
        ChatBinds.items.RemoveAt(i)
        this.sel := 0
        ChatBinds.Save()
        Settings.BindRefresh()
        this.Refresh()
    }

    static OnWheel(steps) => UI.ScrollList(this, steps, 52)

    static Close() {
        if !this.g
            return
        g := this.g
        this.g := 0
        UI.CloseDialog(g)
    }
}

class LoginDlg {
    static g := 0, cv := 0, st := 0, off := 0, hot := 0, hotKind := "", hotKey := ""
    static editId := "", inp := 0, addBtn := 0, inited := false

    static Init() {
        if this.inited
            return
        this.inited := true
        HotIf(HotCond("loginDlgKeys", (*) => LoginDlg.g && WinActive("ahk_id " LoginDlg.g.Hwnd)))
        Hotkey("Enter", (*) => LoginDlg.Submit(), "On")
        Hotkey("NumpadEnter", (*) => LoginDlg.Submit(), "On")
        HotIf()
    }

    static Open() {
        this.Close(false)
        this.Init()
        S := Settings
        this.off := 0
        this.hot := 0
        this.hotKind := ""
        this.hotKey := ""
        this.editId := ""
        g := Gui("-Caption +Border +Owner" S.g.Hwnd)
        g.BackColor := Th.s.card
        g.MarginX := 0, g.MarginY := 0
        W := 540
        H := 520
        this.g := g
        UI.Label(g, 24, 18, 400, 34, "Команды при входе", Th.s.hi, "s14 bold", Th.s.card)
        UI.Label(g, 24, 46, 480, 18, "Отметь, что показывать в карточке, и добавь свои команды", Th.s.dim, "s10 norm", Th.s.card)
        UI.Btn(g, W - 52, 20, 28, 28, "", () => LoginDlg.Close(), "ghost", Th.c.card, "close")
        cv := g.Add("Text", "x24 y80 w492 h300 +0xE +0x100", "")
        cv.OnEvent("Click", (*) => LoginDlg.Click())
        cv.OnEvent("DoubleClick", (*) => LoginDlg.Click())
        Hover.Add(cv, (hot) => LoginDlg.CvHover(hot), true)
        this.cv := cv

        UI.Label(g, 24, 394, 300, 18, "Новая команда", Th.s.dim, "s9 bold", Th.s.card)
        inp := UI.Input(g, 24, 416, 372, 40, "", "", false, Th.c.card)
        SendMessage(0x1501, 1, StrPtr("/команда, например /weather 3"), inp.edit)
        this.inp := inp
        this.addBtn := UI.Btn(g, 404, 416, 112, 40, "Добавить", () => LoginDlg.Submit(), "p", Th.c.card, "plus")
        UI.Btn(g, 24, 468, 150, 40, "Показать все", () => LoginDlg.ShowAll(), "g", Th.c.card)
        UI.Btn(g, W - 24 - 130, 468, 130, 40, "Готово", () => LoginDlg.Close(), "p", Th.c.card)
        this.Draw()
        UI.ApplyZ(g)
        UI.ShowDialog(this, W, H, (*) => LoginDlg.Esc())
        inp.edit.Focus()
    }

    static Esc() {
        if this.editId != "" {
            this.CancelEdit()
            return
        }
        this.Close()
    }

    static Draw() {
        if !this.g
            return
        this.cv.GetPos(, , &pw, &ph)
        st := {rows: Cfg.LoginRows(true), off: this.off, hot: this.hot, hotKind: this.hotKind, editId: this.editId}
        hb := Gfx.LoginListBitmap(pw, ph, st)
        this.off := st.off
        this.st := st
        Gfx.SetImage(this.cv, hb)
    }

    static At() {
        st := this.st
        if !st
            return [0, ""]
        p := UI.CursorIn(this.cv)
        return UI.HitTest(p, st)
    }

    static CvHover(hot) {
        if hot
            this.Tick()
        else {
            this.hot := 0
            this.hotKind := ""
            this.hotKey := ""
            this.Draw()
        }
    }

    static Tick() {
        if !this.g
            return
        a := this.At()
        key := a[1] "|" a[2]
        if key = this.hotKey
            return
        this.hotKey := key
        this.hot := a[1]
        this.hotKind := a[2]
        this.Draw()
    }

    static Changed() {
        ok := Cfg.LoginSaveLists()
        if ok
            Settings.LgRefresh()
        else {
            Cfg.LoginLoad()
            Settings.LgReload()
        }
        this.Draw()
        return ok
    }

    static FindCustom(id) {
        for c in Cfg.LoginCustom {
            if c.id = id
                return c
        }
        return 0
    }

    static Click() {
        a := this.At()
        if !a[1]
            return
        r := this.st.rows[a[1]]
        if a[2] = "del" {
            for i, c in Cfg.LoginCustom {
                if c.id = r.id {
                    Cfg.LoginCustom.RemoveAt(i)
                    break
                }
            }
            Settings.lgOn.Delete(r.id)
            if this.editId = r.id
                this.CancelEdit()
            this.Changed()
            return
        }
        if a[2] = "edit" {
            this.editId := r.id
            this.inp.edit.Value := r.cmd
            UI.BtnSet(this.addBtn, "Сохранить", "check")
            this.inp.edit.Focus()
            DllCall("SendMessageW", "Ptr", this.inp.edit.Hwnd, "UInt", 0xB1, "Ptr", 0, "Ptr", -1)
            this.Draw()
            return
        }
        if r.custom {
            c := this.FindCustom(r.id)
            if c
                c.hide := !c.hide
        } else if Cfg.LoginHide.Has(r.id)
            Cfg.LoginHide.Delete(r.id)
        else
            Cfg.LoginHide[r.id] := true
        this.Changed()
    }

    static CancelEdit() {
        this.editId := ""
        this.inp.edit.Value := ""
        UI.BtnSet(this.addBtn, "Добавить", "plus")
        this.Draw()
    }

    static Submit() {
        txt := Trim(RegExReplace(this.inp.edit.Value, "\R+", " "))
        if txt = "" {
            Toast("Введите команду")
            return
        }
        if StrLen(txt) > 120 {
            Toast("Слишком длинная команда (максимум 120 символов)")
            return
        }
        for d in Cfg.LoginDefs {
            if d[1] = txt {
                Toast("Такая команда уже есть")
                return
            }
        }
        for c in Cfg.LoginCustom {
            if c.cmd = txt && c.id != this.editId {
                Toast("Такая команда уже есть")
                return
            }
        }
        if this.editId != "" {
            c := this.FindCustom(this.editId)
            if c
                c.cmd := txt
            this.editId := ""
            UI.BtnSet(this.addBtn, "Добавить", "plus")
        } else {
            id := "c" Cfg.LoginNext
            Cfg.LoginNext += 1
            Cfg.LoginCustom.Push({id: id, on: true, hide: false, cmd: txt})
            Settings.lgOn[id] := 1
            this.off := 1000000
        }
        if this.Changed()
            this.inp.edit.Value := ""
        this.inp.edit.Focus()
    }

    static ShowAll() {
        Cfg.LoginHide := Map()
        for c in Cfg.LoginCustom
            c.hide := false
        this.Changed()
    }

    static OnWheel(steps) => UI.ScrollList(this, steps, 52)

    static Close(refocus := true) {
        if !this.g
            return
        g := this.g
        this.g := 0
        this.editId := ""
        UI.CloseDialog(g, refocus)
    }
}

class PickList {
    static Reg := Map()
    items := [], sel := 0, hot := 0, hotKind := "", off := 0, rowH := 40, acts := false, empty := ""
    cv := 0, st := 0, hk := ""
    onPick := 0, onApply := 0, onEdit := 0, onDel := 0

    static Item(name, sub := "", sub2 := "", chip := "", fam := false, mark := false)
        => {name: name, sub: sub, sub2: sub2, chip: chip, fam: fam, mark: mark}

    __New(g, x, y, w, h, rowH, acts := false) {
        this.rowH := rowH
        this.acts := acts
        cv := g.Add("Text", Format("x{} y{} w{} h{} +0xE +0x100", x, y, w, h), "")
        this.cv := cv
        PickList.Reg[cv.Hwnd] := this
        cv.OnEvent("Click", (*) => this.Click(false))
        cv.OnEvent("DoubleClick", (*) => this.Click(true))
        Hover.Add(cv, (hot) => this.HoverOn(hot), true)
    }

    static Wheel(steps) {
        MouseGetPos(, , , &ctl, 2)
        if !PickList.Reg.Has(ctl)
            return false
        list := PickList.Reg[ctl]
        UI.ScrollRows(list, steps, 68)
        return true
    }

    Draw() {
        if !this.cv
            return
        this.cv.GetPos(, , &pw, &ph)
        st := {items: this.items, sel: this.sel, hot: this.hot, hotKind: this.hotKind, off: this.off
            , rowH: this.rowH, acts: this.acts, empty: this.empty}
        hb := Gfx.PickListBitmap(pw, ph, st)
        this.off := st.off
        this.st := st
        Gfx.SetImage(this.cv, hb)
    }

    At() {
        st := this.st
        if !st
            return [0, ""]
        p := UI.CursorIn(this.cv)
        for i, r in st.rects {
            if p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4] {
                kind := ""
                d := st.dels[i]
                e := st.edits[i]
                if d && p[1] >= d[1] && p[1] < d[1] + d[3] && p[2] >= d[2] && p[2] < d[2] + d[4]
                    kind := "del"
                else if e && p[1] >= e[1] && p[1] < e[1] + e[3] && p[2] >= e[2] && p[2] < e[2] + e[4]
                    kind := "edit"
                return [i, kind]
            }
        }
        return [0, ""]
    }

    HoverOn(hot) {
        if hot
            this.Tick()
        else {
            this.hot := 0
            this.hotKind := ""
            this.hk := ""
            this.Draw()
        }
    }

    Tick() {
        if !this.cv
            return
        a := this.At()
        key := a[1] "|" a[2]
        if key = this.hk
            return
        this.hk := key
        this.hot := a[1]
        this.hotKind := a[2]
        this.Draw()
    }

    Click(dbl) {
        a := this.At()
        i := a[1]
        if !i
            return
        if a[2] = "edit" && this.onEdit {
            this.onEdit.Call(i)
            return
        }
        if a[2] = "del" && this.onDel {
            this.onDel.Call(i)
            return
        }
        this.sel := i
        this.Draw()
        if dbl && this.onApply
            this.onApply.Call(i)
        else if this.onPick
            this.onPick.Call(i)
    }
}


class FontDlg {
    static list := 0, pv := 0, ed := 0, names := [], pvName := "", sLbl := 0

    static Fonts() => ["Bahnschrift", "Segoe UI", "Segoe UI Semibold", "Arial", "Arial Narrow", "Tahoma", "Verdana", "Calibri", "Candara"
        , "Corbel", "Trebuchet MS", "Century Gothic", "Franklin Gothic Medium", "Lucida Sans Unicode", "Microsoft Sans Serif"
        , "Consolas", "Cascadia Code", "Cascadia Mono", "Georgia", "Cambria", "Constantia", "Palatino Linotype", "Times New Roman"
        , "Courier New", "Roboto", "Inter", "Montserrat", "Open Sans", "Nunito", "Ubuntu", "Comic Sans MS"]

    static Build() {
        S := Settings
        g := S.g
        names := []
        for n in this.Fonts() {
            if Gfx.HasFont(n)
                names.Push(n)
        }
        cur := UI.Font
        sel := 0
        for i, n in names {
            if n = cur
                sel := i
        }
        if !sel {
            names.InsertAt(1, cur)
            sel := 1
        }
        this.names := names
        items := []
        for n in names
            items.Push(PickList.Item(n, "", "", "", true, n = cur))
        pl := PickList(g, 220, 130, 300, 412, 42)
        pl.items := items
        pl.sel := sel
        pl.onPick := (i) => FontDlg.Pick(i)
        pl.onApply := (i) => FontDlg.Apply()
        this.list := pl
        S.pg.Push(pl.cv)
        this.pvName := names[sel]
        pv := g.Add("Text", "x536 y130 w300 h262 +0xE", "")
        this.pv := pv
        S.pg.Push(pv)
        S.Lbl(536, 402, 112, 30, "Размер текста", Th.s.dim, "s10 norm", Th.s.bg)
        S.pg.Push(UI.Btn(g, 652, 401, 32, 32, "−", () => FontDlg.Scale(-5), "g", Th.c.bg))
        this.sLbl := S.Lbl(688, 402, 56, 30, "", Th.s.hi, "s10 bold", Th.s.bg)
        S.pg.Push(UI.Btn(g, 748, 401, 32, 32, "+", () => FontDlg.Scale(5), "g", Th.c.bg))
        Gfx.Init()
        this.sLbl.Text := Round(Gfx.us * 100) "%"
        S.Lbl(536, 442, 300, 18, "Или впиши название шрифта", Th.s.dim, "s10 norm", Th.s.bg)
        e := UI.Input(g, 536, 464, 300, 34, "", "", false, Th.c.bg)
        SendMessage(0x1501, 1, StrPtr("например: Comic Sans MS"), e.edit)
        e.edit.OnEvent("Change", (*) => FontDlg.TypeChange())
        this.ed := e.edit
        S.pg.Push(e.frame, e.edit)
        S.pg.Push(UI.Btn(g, 536, 504, 150, 38, "Применить", () => FontDlg.Apply(), "p", Th.c.bg))
        S.pg.Push(UI.Btn(g, 694, 504, 142, 38, "По умолчанию", () => FontDlg.Reset(), "g", Th.c.bg))
    }

    static DrawPv() {
        if !this.pv
            return
        this.pv.GetPos(, , &pw, &ph)
        Gfx.SetImage(this.pv, Gfx.FontPreviewBitmap(pw, ph, {name: this.pvName}))
    }

    static Pick(i) {
        this.pvName := this.list.items[i].name
        this.ed.Value := ""
        this.DrawPv()
    }

    static TypeChange() {
        t := Trim(this.ed.Value)
        if t != "" && Gfx.HasFont(t) {
            this.pvName := t
            this.DrawPv()
        }
    }

    static Apply() {
        name := Trim(this.ed.Value)
        if name = ""
            name := this.list.items[Max(1, this.list.sel)].name
        if !Gfx.HasFont(name) {
            Toast("Шрифт «" name "» не найден в системе")
            return
        }
        this.Use(name)
    }

    static Reset() {
        this.Use("")
    }

    static Scale(d) {
        Gfx.Init()
        cur := Round(Gfx.us * 100)
        p := Max(85, Min(120, cur + d))
        if p = cur
            return
        if !SaveOption(p, "App", "TextScale", "размер текста")
            return
        Gfx.us := p / 100
        dd := Th.Find(Th.id)
        if dd
            SetTimer(() => Th.Activate(dd, "Размер текста: " p "%"), -1)
    }

    static Use(name) {
        try DirCreate(DATA_DIR)
        if name = "" {
            if IniRead(INI_FILE, "App", "Font", "") != "" {
                try IniDelete(INI_FILE, "App", "Font")
                catch as err
                    return SaveError("шрифт", err)
            }
            name := PickFont()
        } else if !SaveOption(name, "App", "Font", "шрифт")
            return
        UI.Font := name
        Gfx.SetFamily(name)
        d := Th.Find(Th.id)
        if d
            SetTimer(() => Th.Activate(d, "Шрифт «" name "» применён. Быстрое меню обновится после перезапуска"), -1)
    }
}


class IconDlg {
    static cv := 0, st := 0, sel := 1, hotItem := 0, hotCell := 0, hotKey := "", items := [], cur := Map()
    static delBtn := 0, itemOff := 0, iconOff := 0

    static Build() {
        S := Settings
        g := S.g
        this.items := S.defs
        this.cur := Map()
        for item in S.items
            this.cur[item.id] := item.glyph
        this.sel := 1
        this.itemOff := 0, this.iconOff := 0
        this.hotItem := 0
        this.hotCell := 0
        this.hotKey := ""
        cv := g.Add("Text", "x220 y130 w616 h372 +0xE +0x100", "")
        cv.OnEvent("Click", (*) => IconDlg.Click())
        cv.OnEvent("DoubleClick", (*) => IconDlg.Click())
        Hover.Add(cv, (hot) => IconDlg.CvHover(hot), true)
        this.cv := cv
        S.pg.Push(cv)
        S.pg.Push(UI.Btn(g, 220, 514, 120, 36, "Сбросить", () => IconDlg.Reset(), "g", Th.c.bg))
        this.delBtn := UI.Btn(g, 350, 514, 170, 36, "Удалить значок", () => IconDlg.DeleteCustom(), "g", Th.c.bg, "trash")
        S.pg.Push(this.delBtn)
    }

    static Draw() {
        if !this.cv
            return
        this.cv.GetPos(, , &pw, &ph)
        st := {items: this.items, cur: this.cur, sel: this.sel, names: IconNames(), hotItem: this.hotItem, hotCell: this.hotCell
            , itemOff: this.itemOff, iconOff: this.iconOff}
        hb := Gfx.IconPickBitmap(pw, ph, st)
        this.itemOff := st.itemOff, this.iconOff := st.iconOff
        this.st := st
        Gfx.SetImage(this.cv, hb)
        try this.delBtn.Visible := (ThemePage.sub = "icons") && CustomIcons().Has(this.cur[this.items[this.sel][1]])
    }

    static At() {
        st := this.st
        if !st
            return [0, 0]
        p := UI.CursorIn(this.cv)
        ControlGetPos(, , &pw, &ph, this.cv.Hwnd)
        s := A_ScreenDPI / 96
        for r in st.itemR {
            if p[1] >= r[2] && p[1] < r[2] + r[4] && p[2] >= Max(0, r[3]) && p[2] < Min(ph, r[3] + r[5])
                return [r[1], 0]
        }
        for r in st.cellR {
            if p[1] >= r[2] && p[1] < Min(pw, r[2] + r[4]) && p[2] >= Max(28 * s, r[3]) && p[2] < Min(ph, r[3] + r[5])
                return [0, r[1]]
        }
        r := st.addR
        if r && p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= Max(28 * s, r[2]) && p[2] < Min(ph, r[2] + r[4])
            return [0, -1]
        return [0, 0]
    }

    static OnWheel(steps) {
        if !this.cv
            return
        MouseGetPos(, , , &ctl, 2)
        if ctl != this.cv.Hwnd
            return
        p := UI.CursorIn(this.cv)
        s := A_ScreenDPI / 96
        moved := p[1] < 186 * s
            ? UI.ScrollBy(this, "itemOff", steps, 38, this.st.itemMax)
            : UI.ScrollBy(this, "iconOff", steps, 56, this.st.iconMax)
        if moved
            this.Draw()
        return 0
    }

    static CvHover(hot) {
        if hot
            this.Tick()
        else {
            this.hotItem := 0
            this.hotCell := 0
            this.hotKey := ""
            this.Draw()
        }
    }

    static Tick() {
        if !this.cv
            return
        a := this.At()
        key := a[1] "|" a[2]
        if key = this.hotKey
            return
        this.hotKey := key
        this.hotItem := a[1]
        this.hotCell := a[2]
        this.Draw()
    }

    static Click() {
        a := this.At()
        if a[1] {
            this.sel := a[1]
            this.Draw()
            return
        }
        if a[2] = -1 {
            this.AddCustom()
            return
        }
        if a[2]
            this.SetIcon(this.st.names[a[2]])
    }

    static AddCustom() {
        if CustomIcons().Count >= 16 {
            Toast("Можно добавить не больше 16 своих значков - удали ненужные")
            return
        }
        Settings.g.Opt("+OwnDialogs")
        f := FileSelect(3, , "Выбери картинку для значка", "Изображения (*.png; *.jpg; *.jpeg; *.bmp; *.gif; *.ico)")
        if f = ""
            return
        ask := (*) => MsgBox("Перекрасить значок под цвет темы?`n`nДа - одноцветный силуэт, как у встроенных значков.`nНет - оставить исходные цвета картинки."
            , "Свой значок", "YesNo Icon?") = "Yes"
        id := Gfx.IconImport(f, ask)
        if id = "" {
            Toast("Не удалось загрузить картинку")
            return
        }
        if this.SetIcon(id)
            Toast("Свой значок добавлен")
    }

    static DeleteCustom() {
        id := this.cur[this.items[this.sel][1]]
        if !CustomIcons().Has(id)
            return
        if !SaveSettings(path => this.RemoveIcon(path, id), "удаление значка")
            return
        Gfx.CustomFree(id)
        try FileDelete(CustomIconPath(id))
        catch as err
            Toast("Значок отключён, файл остался на диске: " err.Message)
        CustomIcons(true)
        for it in this.items {
            if this.cur[it[1]] = id {
                this.cur[it[1]] := it[2]
                this.Apply(it[1], it[2])
            }
        }
        this.Draw()
    }

    static RemoveIcon(path, id) {
        IniDelete(path, "CustomIcons", id)
        for it in this.items {
            if IniRead(path, "SideIcons", it[1], "") = id
                IniDelete(path, "SideIcons", it[1])
        }
    }

    static SetIcon(name) {
        it := this.items[this.sel]
        if this.cur[it[1]] = name
            return true
        try {
            DirCreate(DATA_DIR)
            if name = it[2]
                IniDelete(INI_FILE, "SideIcons", it[1])
            else
                IniWrite(name, INI_FILE, "SideIcons", it[1])
        } catch as err {
            return SaveError("значок", err)
        }
        this.cur[it[1]] := name
        this.Apply(it[1], name)
        this.Draw()
        return true
    }

    static Apply(id, name) {
        for si in Settings.items {
            if si.id = id {
                si.glyph := name
                Settings.SideDraw(si)
            }
        }
    }

    static ClearIcons(path) {
        if ReadSection(path, "SideIcons") != ""
            IniDelete(path, "SideIcons")
    }

    static Reset() {
        if !SaveSettings(path => this.ClearIcons(path), "сброс значков")
            return
        for it in this.items {
            this.cur[it[1]] := it[2]
            this.Apply(it[1], it[2])
        }
        this.Draw()
    }
}

class ThemePage {
    static cv := 0, chips := 0, filt := "all", off := 0, hot := 0, hotDel := 0, hotEdit := 0, hotFav := 0, sel := 0
    static st := 0, list := [], chipList := [], chipRects := [], hotKey := "", sub := "themes", subs := Map()
    static tabs := 0, tabIds := ["themes", "icons", "fonts", "animations"]
    static motionSwitch := 0, motionCard := 0, speedLabel := 0, speedSwitch := 0, snowChoices := Map()
    static bgMenu := 0, bgCard := 0, bgRows := []

    static ClearAppearance(path) {
        IconDlg.ClearIcons(path)
        for key in ["Font", "TextScale"] {
            if IniRead(path, "App", key, "") != ""
                IniDelete(path, "App", key)
        }
        IniWrite("majestic", path, "App", "Theme")
    }

    static ResetAppearance() {
        current := Th.Find(Th.id)
        if current && current.HasProp("previousTheme") {
            previous := Th.Find(current.previousTheme)
            if !previous || previous.id = current.id
                previous := Th.Find("majestic")
            SetTimer(() => Th.Activate(previous, "Применена тема «" previous.name "»"), -1)
            return
        }
        if !SaveSettings(path => this.ClearAppearance(path), "сброс оформления")
            return
        UI.Font := PickFont()
        Gfx.SetFamily(UI.Font)
        Gfx.us := 1
        d := Th.Find("majestic")
        if d
            SetTimer(() => Th.Activate(d, "Оформление сброшено"), -1)
    }

    static BuildAnimations() {
        S := Settings, g := S.g
        this.motionCard := S.Cd(220, 126, 616, 136, "Интерфейс")
        S.Lbl(238, 162, 206, 36, "Анимации интерфейса", Th.s.txt)
        this.motionSwitch := UI.Seg(g, 458, 162, 360, 36, ["Включены", "Выключены"], Motion.opts["Enabled"])
        S.WatchChoice(this.motionSwitch, (*) => ThemePage.SaveMotion())
        this.speedLabel := S.Lbl(238, 210, 206, 36, "Скорость анимаций", Th.s.txt)
        this.speedSwitch := speed := UI.Seg(g, 458, 210, 360, 36, ["Быстро", "Обычно", "Медленно"], Motion.opts["Speed"])
        S.WatchChoice(speed, Motion.Save.Bind(Motion, "Speed", speed))
        S.pg.Push(this.motionSwitch, speed)

        this.bgCard := S.Cd(220, 274, 616, 236, "Фоновые анимации")
        this.bgLabel := S.Lbl(238, 310, 206, 36, "Вид анимации", Th.s.txt)
        this.bgMenu := UI.Btn(g, 458, 310, 360, 36, Winter.enabled ? "Снег" : "Без анимации",
            () => ThemePage.BackgroundMenu(), "sel", Th.c.card, Winter.enabled ? "snowflake" : "")
        S.pg.Push(this.bgMenu)
        rows := [["count", "Количество снежинок", ["Мало", "Нормально", "Много"]],
            ["speed", "Скорость падения", ["Медленно", "Нормально", "Быстро"]],
            ["garland", "Режим гирлянды", ["Постоянный", "Мерцание", "Волна"]]]
        for i, row in rows {
            key := row[1]
            y := 358 + (i - 1) * 48
            label := S.Lbl(238, y, 206, 36, row[2], Th.s.txt)
            seg := UI.Seg(g, 458, y, 360, 36, row[3], Winter.Nearest(key, Winter.%key%))
            this.snowChoices[key] := seg
            this.bgRows.Push(label, seg)
            for eventName in ["Click", "DoubleClick"]
                seg.OnEvent(eventName, ThemePage.SelectSnow.Bind(ThemePage, key))
            S.pg.Push(seg)
        }
    }

    static BackgroundMenu() {
        items := [{tx: "Без анимации", ic: "minus", on: !Winter.enabled, fn: () => ThemePage.SelectBackground(false)},
            {tx: "Снег", ic: "snowflake", on: Winter.enabled, fn: () => ThemePage.SelectBackground(true)}]
        CatMenu.Show(Settings.g, this.bgMenu, items, 360)
    }

    static SaveMotion() {
        Motion.Save("Enabled", this.motionSwitch)
        this.LayoutAnimations()
    }

    static LayoutAnimations() {
        enabled := Motion.enabled
        this.speedLabel.Visible := enabled
        this.speedSwitch.Visible := enabled
        this.motionCard.Move(, , , enabled ? 136 : 88)
        UI.CardDraw(this.motionCard)
        y := enabled ? 274 : 226
        this.bgLabel.Move(, y + 36)
        this.bgMenu.Move(, y + 36)
        for i, c in this.bgRows {
            c.Move(, y + 84 + ((i-1)//2)*48)
            c.Visible := Winter.enabled
        }
        this.bgCard.Move(, y, , Winter.enabled ? 236 : 88)
        UI.CardDraw(this.bgCard)
    }

    static SelectBackground(enabled) {
        if enabled = Winter.enabled || !SaveOption(enabled, "Winter", "Enabled")
            return
        Winter.enabled := enabled
        UI.BtnSet(this.bgMenu, enabled ? "Снег" : "Без анимации", enabled ? "snowflake" : "")
        this.LayoutAnimations()
        Winter.Start()
        if !enabled
            DllCall("RedrawWindow", "Ptr", Settings.g.Hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x185)
    }

    static SelectSnow(key, *) {
        Winter.%key% := Winter.presets[key][UI.SegGet(this.snowChoices[key])]
        if key = "count"
            Winter.ResizeFlakes()
        if Winter.enabled
            Winter.Tick()
        Winter.Save()
    }

    static Build() {
        S := Settings
        g := S.g
        S.BeginPage("themes")
        this.subs := Map()
        this.cv := 0, this.chips := 0, this.st := 0
        this.motionSwitch := this.motionCard := this.speedLabel := this.speedSwitch := this.bgLabel := 0
        this.snowChoices := Map()
        this.bgMenu := 0, this.bgCard := 0, this.bgRows := []
        FontDlg.list := 0, FontDlg.ed := 0, FontDlg.pv := 0, FontDlg.sLbl := 0
        IconDlg.cv := 0, IconDlg.delBtn := 0, IconDlg.st := 0
        S.PageHead("Кастомизация", "Темы, значки, шрифты и анимации", 190)
        this.tabs := UI.Seg(g, 456, 68, 380, 28, ["Темы", "Значки", "Шрифты", "Анимации"], 1, Th.c.bg)
        for eventName in ["Click", "DoubleClick"]
            this.tabs.OnEvent(eventName, (*) => ThemePage.OpenTab(ThemePage.tabIds[UI.SegGet(ThemePage.tabs)]))
        S.pg.Push(this.tabs)
        this.common := S.pg
    }

    static BuildThemes() {
        S := Settings, g := S.g
        hints := g.Add("Text", Format("x{} y{} w{} h{} +0xE", S.SIDE, S.H - S.STRIP + 1, S.W - S.SIDE, S.STRIP - 1), "")
        hints.GetPos(, , &hw, &hh)
        Gfx.SetImage(hints, Gfx.HintsBitmap(hw, hh, "применить"))
        Winter.AddCards(hints)
        S.pg.Push(hints)
        ch := g.Add("Text", "x220 y128 w420 h28 +0xE +0x100", "")
        Hover.Group(ch, () => Hover.ChipAt(ch, ThemePage.chipRects), () => ThemePage.ChipsDraw())
        ch.OnEvent("Click", (*) => ThemePage.ChipClick())
        ch.OnEvent("DoubleClick", (*) => ThemePage.ChipClick())
        this.chips := ch
        S.pg.Push(ch)
        this.shareBtn := UI.Btn(g, 644, 126, 116, 32, "Поделиться", () => ThemePage.Share(), "io", Th.c.bg, "link")
        S.pg.Push(this.shareBtn)
        S.pg.Push(UI.Btn(g, 768, 126, 68, 32, "Своя", () => ThemeDlg.Open(), "p", Th.c.bg))
        cv := g.Add("Text", Format("x220 y168 w{} h350 +0xE +0x100", S.CW + Gfx.GridGutter), "")
        cv.OnEvent("Click", (*) => ThemePage.CvClick())
        cv.OnEvent("DoubleClick", (*) => ThemePage.CvClick())
        Hover.Add(cv, (hot) => ThemePage.CvHover(hot), true)
        this.cv := cv
        S.pg.Push(cv)
        S.pg.Push(UI.Btn(g, 712, 526, 124, 32, "Сбросить вид", () => ThemePage.ResetAppearance(), "g", Th.c.bg))
        Winter.AddCards(cv)

        HotIf(HotCond("thKeys", (*) => ThemePage.KeysOK()))
        Hotkey("Up", (*) => ThemePage.Move(-3), "On")
        Hotkey("Down", (*) => ThemePage.Move(3), "On")
        Hotkey("Left", (*) => ThemePage.Move(-1), "On")
        Hotkey("Right", (*) => ThemePage.Move(1), "On")
        Hotkey("Enter", (*) => ThemePage.Activate(), "On")
        Hotkey("NumpadEnter", (*) => ThemePage.Activate(), "On")
        Hotkey("Tab", (*) => ThemePage.CycleChip(1), "On")
        Hotkey("+Tab", (*) => ThemePage.CycleChip(-1), "On")
        HotIf()
    }

    static OpenTab(id, *) {
        if id != this.sub
            Settings.SwitchSubTab(() => ThemePage.ApplySub(id), 120, Settings.H)
    }

    static ApplySub(id) {
        S := Settings
        if id != this.sub && this.subs.Has(this.sub)
            S.HideControls(this.subs[this.sub])
        this.sub := id
        if !this.subs.Has(id) {
            UI.ToBack(S.snowBg)
            S.pg := []
            switch id {
                case "themes": this.BuildThemes()
                case "icons": IconDlg.Build()
                case "fonts": FontDlg.Build()
                case "animations": this.BuildAnimations()
            }
            this.subs[id] := S.pg
            UI.ApplyZ(S.pg)
        }
        ; Only the current tab participates in the outer page's visibility changes.
        S.pg := this.common.Clone()
        S.pg.Push(this.subs[id]*)
        S.pages["themes"] := S.pg
        for c in this.subs[id]
            c.Visible := true
        for i, tab in this.tabIds
            if tab = id && UI.SegGet(this.tabs) != i
                UI.SegSet(this.tabs, i)
        switch id {
            case "themes": this.Refresh()
            case "animations": this.LayoutAnimations()
            case "icons": IconDlg.Draw()
            case "fonts":
                FontDlg.list.Draw()
                FontDlg.DrawPv()
        }
    }

    static KeysOK() => Settings.g && Settings.cur = "themes" && ThemePage.sub = "themes" && WinActive("ahk_id " Settings.g.Hwnd)

    static Refresh(animate := false) {
        if !this.cv
            return
        Th.Defs := Th.All()
        nd := 0
        nl := 0
        nf := 0
        for d in Th.Defs {
            if d.kind = "light"
                nl += 1
            else
                nd += 1
            if ThemeFav(d.id)
                nf += 1
        }
        this.chipList := [["Все", Th.Defs.Length, "all"], ["Избранные", nf, "fav"], ["Тёмные", nd, "dark"], ["Светлые", nl, "light"]]
        if this.filt = "fav" && nf = 0
            this.filt := "all"
        out := []
        for d in Th.Defs {
            if this.filt = "all" || (this.filt = "fav" ? ThemeFav(d.id) : d.kind = this.filt)
                out.Push(d)
        }
        this.list := out
        if this.sel > out.Length
            this.sel := 0
        this.ChipsDraw()
        this.Draw(animate)
    }

    static ChipsDraw() {
        this.chips.GetPos(, , &pw, &ph)
        sel := 1
        for i, c in this.chipList {
            if c[3] = this.filt
                sel := i
        }
        st := {chips: this.chipList, sel: sel, hot: Hover.Index(this.chips), rects: []}
        Gfx.SetImage(this.chips, Gfx.ChipsBitmap(pw, ph, st))
        this.chipRects := st.rects
    }

    static ChipClick() {
        p := UI.CursorIn(this.chips)
        for i, r in this.chipRects {
            if p[1] >= r[1] && p[1] < r[1] + r[2] {
                this.filt := this.chipList[i][3]
                this.off := 0
                this.sel := 0
                this.Refresh()
                return
            }
        }
    }

    static CycleChip(d) {
        i := 1
        for k, c in this.chipList {
            if c[3] = this.filt
                i := k
        }
        i := Mod(i - 1 + d + this.chipList.Length, this.chipList.Length) + 1
        this.filt := this.chipList[i][3]
        this.off := 0
        this.sel := 0
        this.Refresh()
    }

    static Draw(animate := false) {
        this.cv.GetPos(, , &pw, &ph)
        st := {list: this.list, active: Th.id, off: this.off, hot: this.hot, hotDel: this.hotDel, hotEdit: this.hotEdit, hotFav: this.hotFav, sel: this.sel}
        hb := Gfx.ThemesBitmap(pw, ph, st)
        this.off := st.off
        this.st := st
        if animate
            Motion.Bitmap(this.cv, hb)
        else {
            Motion.Stop(this.cv.Hwnd, true)
            Gfx.SetImage(this.cv, hb)
        }
    }

    static At() {
        st := this.st
        if !st
            return [0, ""]
        p := UI.CursorIn(this.cv)
        ControlGetPos(, , &pw, &ph, this.cv.Hwnd)
        if p[1] < 0 || p[2] < 0 || p[1] >= pw || p[2] >= ph
            return [0, ""]
        for i, r in st.favs {
            if r && p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, "fav"]
        }
        return UI.HitTest(p, st)
    }

    static CvHover(hot) {
        if hot
            this.Tick()
        else {
            this.hot := 0
            this.hotDel := 0
            this.hotEdit := 0
            this.hotFav := 0
            this.hotKey := ""
            this.Draw(true)
        }
    }

    static Tick() {
        a := this.At()
        key := a[1] "|" a[2]
        if key = this.hotKey
            return
        this.hotKey := key
        this.hot := a[1]
        this.hotDel := (a[2] = "del") ? a[1] : 0
        this.hotEdit := (a[2] = "edit") ? a[1] : 0
        this.hotFav := (a[2] = "fav") ? a[1] : 0
        this.Draw(true)
    }

    static CvClick() {
        a := this.At()
        if !a[1]
            return
        d := this.list[a[1]]
        if a[2] = "fav" {
            ThemeFavToggle(d.id)
            this.Refresh(this.filt != "fav")
            return
        }
        if a[2] = "del" {
            this.Remove(d)
            return
        }
        if a[2] = "edit" {
            ThemeDlg.Open(d)
            return
        }
        this.sel := a[1]
        Th.Choose(d.id)
    }

    static Remove(d) {
        TrgPrompt.Open("Удаление темы", "Удалить тему «" d.name "»?", "Удалить", "trash", () => this.ConfirmRemove(d.id))
    }

    static ConfirmRemove(id) {
        Th.DelCustom(id)
        this.Refresh()
    }

    static Move(d) {
        n := this.list.Length
        if n = 0
            return
        if this.sel = 0
            this.sel := 1
        else
            this.sel := Min(n, Max(1, this.sel + d))
        s := A_ScreenDPI / 96
        ControlGetPos(, , , &ph, this.cv.Hwnd)
        y := ((this.sel - 1) // 3) * 134 * s
        if y - this.off < 0
            this.off := y
        else if y + 122 * s - this.off > ph
            this.off := y + 122 * s - ph + 6 * s
        this.Draw()
    }

    static Activate() {
        if this.sel = 0 || this.sel > this.list.Length
            return
        Th.Choose(this.list[this.sel].id)
    }

    static OnWheel(steps) => UI.ScrollList(this, steps, 70)

    static OnShow() => this.ApplySub(this.sub)

    static Share() {
        rows := [{tx:"Экспорт текущей темы", ic:"upload", on:false, fn:() => this.ExportTheme()}
            , {tx:"Экспорт всех моих тем", ic:"upload", on:false, fn:() => this.ExportTheme(true)}
            , {tx:"Импорт тем", ic:"download", on:false, fn:() => this.ImportTheme()}]
        CatMenu.Show(Settings.g, this.shareBtn, rows, 260)
    }

    static ThemeJson(d) {
        out := '{`n  "name": ' Json.Q(d.name) ',`n  "kind": ' Json.Q(d.kind)
        out .= ',`n  "hc": ' ((d.HasProp("hc") && d.hc) ? "true" : "false")
        for k in Th.OvKeys
            out .= ',`n  "' k 'Auto": ' (ThemeDlg.Hex(d, k) = "" ? "true" : "false")
        for k, v in Th.Pal(d).OwnProps()
            out .= ',`n  "' (k = "acc" ? "accent" : k) '": "' Format("{:06X}", v) '"'
        return out "`n}`n"
    }

    static CollectionJson() {
        entries := "", active := 1, count := 0
        for theme in Th.All() {
            if !theme.HasProp("custom") && !theme.HasProp("edited")
                continue
            count += 1
            if theme.id = Th.id
                active := count
            entries .= (count > 1 ? ",`n" : "") this.ThemeJson(theme)
        }
        return count ? '{"active": ' active ', "themes": [`n' entries '`n]}`n' : ""
    }

    static ExportTheme(allThemes := false) {
        d := Th.Find(Th.id)
        if !d
            return Toast("Не удалось найти текущую тему")
        try data := allThemes ? this.CollectionJson() : this.ThemeJson(d)
        catch as err
            return Toast("Не удалось сохранить тему: " err.Message, 3200)
        if data = ""
            return Toast("Нет созданных или изменённых тем")
        name := allThemes ? "themes" : RegExReplace(d.name, '[\\/:*?"<>|\x00-\x1F]', "_")
        UI.ExportJsonFile("MJBinder_" name, "Экспорт тем", "Тема", data,
            allThemes ? "Коллекция тем сохранена" : "Тема сохранена: " d.name)
    }

    static ImportTheme() {
        Settings.g.Opt("+OwnDialogs")
        f := FileSelect(1, A_Desktop, "Импорт тем", "Темы (*.json; *.ini; *.txt)")
        if f = ""
            return
        try {
            this.ImportData(FileRead(f, "UTF-8"))
        } catch as e {
            Toast("Не удалось импортировать темы: " e.Message, 3200)
        }
    }

    static ImportData(raw) {
        data := RegExMatch(LTrim(raw), "^\{") ? Json.Parse(raw) : raw
        collection := data is Map && data.Has("themes")
        entries := collection ? data["themes"] : [data]
        if !(entries is Array) || !entries.Length
            throw Error("Нет списка тем")
        active := collection ? data.Get("active", 1) : 1
        seen := Map(), ids := Map(), added := [], target := ""
        seen.CaseSense := "On"
        for theme in Th.All() {
            ids[theme.id] := true
            seen[this.ThemeJson(theme)] := theme.id
        }
        stamp := A_TickCount
        for i, entry in entries {
            if collection && !(entry is Map)
                throw Error("Некорректная тема №" i)
            d := this.ParseTheme(entry)
            signature := this.ThemeJson(d)
            if seen.Has(signature) {
                if i = active
                    target := seen[signature]
                continue
            }
            d.id := "u" stamp "_" i
            while ids.Has(d.id)
                d.id .= "1"
            ids[d.id] := true
            seen[signature] := d.id
            d.previousTheme := Th.id
            added.Push(d)
            if i = active
                target := d.id
        }
        if !added.Length {
            if target != "" && target != Th.id
                return Th.Choose(target)
            return Toast("Все темы уже есть в списке")
        }
        if SaveSettings(path => this.WriteThemes(path, added), "импорт тем") {
            if target = Th.id
                Th.Reapply(target)
            else
                Th.Choose(target != "" ? target : added[1].id)
        }
    }

    static WriteThemes(path, added) {
        for d in added
            IniWrite(Th.Enc(d), path, "Themes", d.id)
    }

    static ParseTheme(raw) {
        m := Map()
        if raw is Map || RegExMatch(LTrim(raw), "^\{") {
            for k, v in (raw is Map ? raw : Json.Parse(raw))
                m[StrLower(k)] := String(v)
        } else {
            for ln in StrSplit(raw, "`n", "`r") {
                p := InStr(ln, "=")
                if p
                    m[StrLower(Trim(SubStr(ln, 1, p - 1)))] := Trim(SubStr(ln, p + 1))
            }
        }
        name := Trim(m.Get("name", ""))
        if RegExMatch(name, "[\r\n|]")
            throw Error("Недопустимый символ в названии темы")
        kind := (StrLower(m.Get("kind", m.Get("type", "dark"))) = "light") ? "light" : "dark"
        bg := LTrim(m.Get("bg", m.Get("background", "")), "#")
        acc := LTrim(m.Get("accent", m.Get("acc", "")), "#")
        if name = "" || !Th.IsHex(bg) || !Th.IsHex(acc)
            throw Error("нужны поля name, bg и accent (цвета в формате RRGGBB)")
        ov := Map()
        for k in Th.OvKeys {
            v := m.Get(k "auto", "0") = "1" ? "" : LTrim(m.Get(k, ""), "#")
            ov[k] := Th.IsHex(v) ? Integer("0x" v) : ""
        }
        return {name:name, kind:kind, bg:Integer("0x" bg), acc:Integer("0x" acc)
            , side:ov["side"], card:ov["card"], bar:ov["bar"], hc:m.Get("hc", "0") = "1"}
    }
}

class ColorPick {
    static g := 0, ed := 0, eh := 0, sv := 0, hb := 0, pl := 0, sw := 0
    static h := 210.0, s := 0.0, v := 0.5, hexNow := "", dragHwnd := 0
    static closedAt := 0, closedHwnd := 0
    static mouseFn := ObjBindMethod(ColorPick, "Mouse")
    static messages := [0x201, 0x203, 0x200, 0x202, 0x215]
    static Cols := ["0D1117", "1E1E1E", "2A2A2E", "111827", "1B1530", "0B1F1A", "241616", "F4F4F5"
        , "4F8CFF", "7C5CFF", "E05CFF", "FF5C8A", "FF8A3D", "FFC53D", "3DDC97", "2DD4D4"]
    static HueCols := [0xFFFF0000, 0xFFFFFF00, 0xFF00FF00, 0xFF00FFFF, 0xFF0000FF, 0xFFFF00FF, 0xFFFF0000]

    static Hsv2Rgb(h, s, v) {
        h := Mod(h, 360) / 60
        i := Floor(h)
        f := h - i
        p := v * (1 - s), q := v * (1 - s * f), t := v * (1 - s * (1 - f))
        if i = 0 {
            r := v, g := t, b := p
        } else if i = 1 {
            r := q, g := v, b := p
        } else if i = 2 {
            r := p, g := v, b := t
        } else if i = 3 {
            r := p, g := q, b := v
        } else if i = 4 {
            r := t, g := p, b := v
        } else {
            r := v, g := p, b := q
        }
        return (Round(r * 255) << 16) | (Round(g * 255) << 8) | Round(b * 255)
    }

    static Rgb2Hsv(c, &h, &s, &v) {
        r := ((c >> 16) & 255) / 255
        g := ((c >> 8) & 255) / 255
        b := (c & 255) / 255
        mx := Max(r, g, b), mn := Min(r, g, b), d := mx - mn
        v := mx
        s := (mx = 0) ? 0 : d / mx
        if d > 0 {
            if mx = r
                h := 60 * Mod((g - b) / d, 6)
            else if mx = g
                h := 60 * ((b - r) / d + 2)
            else
                h := 60 * ((r - g) / d + 4)
            if h < 0
                h += 360
        }
    }

    static GradRR(gr, x, y, w, h, r, x1, y1, x2, y2, c1, c2, cols := 0) {
        p1 := Buffer(8, 0), p2 := Buffer(8, 0)
        NumPut("Float", x1, "Float", y1, p1)
        NumPut("Float", x2, "Float", y2, p2)
        br := 0
        DllCall("gdiplus\GdipCreateLineBrush", "Ptr", p1, "Ptr", p2, "UInt", c1, "UInt", c2, "Int", 3, "Ptr*", &br)
        if !br
            return
        if cols {
            n := cols.Length
            cb := Buffer(4 * n, 0), pb := Buffer(4 * n, 0)
            for i, c in cols {
                NumPut("UInt", c, cb, (i - 1) * 4)
                NumPut("Float", (i - 1) / (n - 1), pb, (i - 1) * 4)
            }
            DllCall("gdiplus\GdipSetLinePresetBlend", "Ptr", br, "Ptr", cb, "Ptr", pb, "Int", n)
        }
        pt := Gfx.Path(x, y, w, h, r)
        DllCall("gdiplus\GdipFillPath", "Ptr", gr, "Ptr", br, "Ptr", pt)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", br)
        DllCall("gdiplus\GdipDeletePath", "Ptr", pt)
    }

    static PalRect(i, w, h, sc) {
        n := 8
        gap := 6 * sc
        sz := (w - (n - 1) * gap) / n
        return [Mod(i - 1, n) * (sz + gap), ((i - 1) // n) * (sz + gap), sz]
    }

    static Open(ed) {
        dlg := ThemeDlg.g
        if !dlg
            return
        if this.closedHwnd = ed.Hwnd && A_TickCount - this.closedAt < 400 {
            this.closedHwnd := 0
            return
        }
        this.Close()
        this.ed := ed
        t := StrUpper(LTrim(Trim(ed.Value), "#"))
        rgb := Th.IsHex(t) ? Integer("0x" t) : 0x808080
        h := this.h, s := 0.0, v := 0.0
        this.Rgb2Hsv(rgb, &h, &s, &v)
        this.h := h, this.s := s, this.v := v
        this.hexNow := Format("{:06X}", rgb)

        winW := 260
        winH := 324
        g := Gui("-Caption +Border +Owner" dlg.Hwnd)
        g.BackColor := Th.s.card
        g.MarginX := 0, g.MarginY := 0
        this.g := g
        this.sv := g.Add("Text", "x16 y16 w228 h150 +0xE +0x100", "")
        this.hb := g.Add("Text", "x16 y178 w228 h16 +0xE +0x100", "")
        this.pl := g.Add("Text", "x16 y208 w228 h54 +0xE +0x100", "")
        this.sw := g.Add("Text", "x16 y276 w36 h36 +0xE", "")
        e := UI.Input(g, 60, 276, 108, 36, this.hexNow, "Limit7 Uppercase", false, Th.c.card)
        this.eh := e.edit
        e.edit.OnEvent("Change", (*) => ColorPick.OnHex())
        UI.Btn(g, 176, 276, 68, 36, "Готово", () => ColorPick.Close(), "p", Th.c.card)
        UI.ApplyZ(g)
        UI.Frame(g)
        g.OnEvent("Escape", (*) => ColorPick.Close())
        Hover.Start(g)
        this.Paint(true)

        WinGetPos(&dx, &dy, &dw, &dh, "ahk_id " dlg.Hwnd)
        sc := A_ScreenDPI / 96
        pw := Round(winW * sc), ph := Round(winH * sc)
        mi := Buffer(40, 0)
        NumPut("UInt", 40, mi)
        hm := DllCall("MonitorFromWindow", "Ptr", dlg.Hwnd, "UInt", 2, "Ptr")
        DllCall("GetMonitorInfoW", "Ptr", hm, "Ptr", mi)
        wl := NumGet(mi, 20, "Int"), wt := NumGet(mi, 24, "Int"), wr := NumGet(mi, 28, "Int"), wb := NumGet(mi, 32, "Int")
        x := dx + dw + Round(10 * sc)
        if x + pw > wr
            x := dx - pw - Round(10 * sc)
        if x < wl
            x := Max(wl, dx + dw - pw - Round(24 * sc))
        y := Max(wt, Min(dy + Round(70 * sc), wb - ph))
        Motion.Open(g)
        g.Show(Format("w{} h{} x{} y{}", winW, winH, x, y))
        for msg in this.messages
            OnMessage(msg, this.mouseFn, -1)
    }

    static Close(outside := false) {
        if !this.g
            return
        g := this.g
        for msg in this.messages
            OnMessage(msg, this.mouseFn, 0)
        this.ReleaseDrag()
        this.g := 0
        if outside {
            this.closedAt := A_TickCount
            try this.closedHwnd := this.ed.Hwnd
        }
        try Hover.Stop(g)
        try Hover.RemoveGui(g)
        try UI.Forget(g, false)
        try Motion.Close(g)
        if !outside && ThemeDlg.g
            try WinActivate("ahk_id " ThemeDlg.g.Hwnd)
    }

    static ReleaseDrag() {
        if !this.dragHwnd
            return
        this.dragHwnd := 0
        if DllCall("GetCapture", "Ptr") = this.g.Hwnd
            DllCall("ReleaseCapture")
    }

    static Mouse(w, l, msg, hwnd) {
        if !this.g
            return
        down := msg = 0x201 || msg = 0x203
        if !down && (!this.dragHwnd || hwnd != this.g.Hwnd)
            return
        if msg = 0x215 { ; WM_CAPTURECHANGED
            this.dragHwnd := 0
            this.PaintPalette()
            return
        }
        ; Signed client coordinates allow dragging beyond the control edges.
        x := (l << 48) >> 48
        y := (l << 32) >> 48
        if down {
            if hwnd = this.pl.Hwnd {
                this.PickPal(x, y)
                return 0
            }
            if hwnd != this.sv.Hwnd && hwnd != this.hb.Hwnd
                return
            ; The GUI receives WM_CAPTURECHANGED even if the drag leaves the original control.
            DllCall("SetCapture", "Ptr", this.g.Hwnd, "Ptr")
            this.dragHwnd := hwnd
        }
        ControlGetPos(&left, &top, &width, &height, this.dragHwnd)
        if !down
            x -= left, y -= top
        this.Drag(x, y, width, height)
        if msg = 0x202 || (msg = 0x200 && !(w & 1)) {
            this.ReleaseDrag()
            this.PaintPalette()
        }
        return 0
    }

    static Drag(mx, my, w, h) {
        if this.dragHwnd = this.sv.Hwnd {
            ns := Min(1, Max(0, mx / w))
            nv := 1 - Min(1, Max(0, my / h))
            if ns = this.s && nv = this.v
                return
            this.s := ns, this.v := nv
        } else {
            nh := Min(359.99, Max(0, mx / w * 360))
            if nh = this.h
                return
            this.h := nh
        }
        this.Apply(true)
    }

    static PickPal(mx, my) {
        ControlGetPos(, , &w, &h, this.pl.Hwnd)
        sc := A_ScreenDPI / 96
        for i, c in this.Cols {
            r := this.PalRect(i, w, h, sc)
            if mx >= r[1] && mx < r[1] + r[3] && my >= r[2] && my < r[2] + r[3] {
                h0 := this.h, s0 := 0.0, v0 := 0.0
                this.Rgb2Hsv(Integer("0x" c), &h0, &s0, &v0)
                this.h := h0, this.s := s0, this.v := v0
                this.Apply()
                return
            }
        }
    }

    static Apply(quick := false) {
        hex := Format("{:06X}", this.Hsv2Rgb(this.h, this.s, this.v))
        this.hexNow := hex
        this.eh.Value := hex
        this.ed.Value := hex
        this.Paint(!quick)
        ThemeDlg.Prev()
    }

    static OnHex() {
        if !this.g
            return
        t := StrUpper(LTrim(Trim(this.eh.Value), "#"))
        if t = this.hexNow || !Th.IsHex(t)
            return
        h := this.h, s := 0.0, v := 0.0
        this.Rgb2Hsv(Integer("0x" t), &h, &s, &v)
        this.h := h, this.s := s, this.v := v
        this.hexNow := t
        this.ed.Value := t
        this.Paint(true)
        ThemeDlg.Prev()
    }

    static Paint(all := true) {
        c := Th.c.card
        this.sv.GetPos(, , &w, &h)
        Gfx.SetImage(this.sv, Gfx.Render(w, h, (cx) => ColorPick.DrawSV(cx), c))
        if this.dragHwnd != this.sv.Hwnd {
            this.hb.GetPos(, , &w, &h)
            Gfx.SetImage(this.hb, Gfx.Render(w, h, (cx) => ColorPick.DrawHue(cx), c))
        }
        this.sw.GetPos(, , &w, &h)
        Gfx.SetImage(this.sw, Gfx.Render(w, h, (cx) => ColorPick.DrawSw(cx), c))
        if all
            this.PaintPalette()
    }

    static PaintPalette() {
        this.pl.GetPos(, , &w, &h)
        Gfx.SetImage(this.pl, Gfx.Render(w, h, (cx) => ColorPick.DrawPal(cx), Th.c.card))
    }

    static DrawSV(cx) {
        s := cx.s, w := cx.w, h := cx.h, gr := cx.gr
        rgb := this.Hsv2Rgb(this.h, this.s, this.v)
        hc := 0xFF000000 | this.Hsv2Rgb(this.h, 1, 1)
        r := 10 * s
        this.GradRR(gr, 0, 0, w, h, r, 0, 0, w, 0, 0xFFFFFFFF, hc)
        this.GradRR(gr, 0, 0, w, h, r, 0, 0, 0, h, 0x00000000, 0xFF000000)
        Gfx.StrokeRR(gr, 0.5, 0.5, w - 1, h - 1, r, Th.c.line, 1)
        kr := 7 * s
        px := this.s * w, py := (1 - this.v) * h
        Gfx.StrokeEllipse(gr, px - kr, py - kr, 2 * kr, 0x80000000, 3.5 * s)
        Gfx.StrokeEllipse(gr, px - kr, py - kr, 2 * kr, 0xFFFFFFFF, 2 * s)
        Gfx.FillEllipse(gr, px - kr + 2.5 * s, py - kr + 2.5 * s, 2 * kr - 5 * s, 0xFF000000 | rgb)
    }

    static DrawHue(cx) {
        s := cx.s, w := cx.w, h := cx.h, gr := cx.gr
        bh := 10 * s
        this.GradRR(gr, 0, (h - bh) / 2, w, bh, bh / 2, 0, 0, w, 0, 0xFFFF0000, 0xFFFF0000, this.HueCols)
        kd := h - 1 * s
        kx := Min(Max(this.h / 360 * w, kd / 2), w - kd / 2)
        hc := 0xFF000000 | this.Hsv2Rgb(this.h, 1, 1)
        Gfx.FillEllipse(gr, kx - kd / 2, (h - kd) / 2, kd, 0xFFFFFFFF)
        Gfx.FillEllipse(gr, kx - kd / 2 + 3 * s, (h - kd) / 2 + 3 * s, kd - 6 * s, hc)
        Gfx.StrokeEllipse(gr, kx - kd / 2 + 0.5, (h - kd) / 2 + 0.5, kd - 1, 0x40000000, 1)
    }

    static DrawSw(cx) {
        s := cx.s
        rgb := this.Hsv2Rgb(this.h, this.s, this.v)
        Gfx.FillRR(cx.gr, 0, 0, cx.w, cx.h, 10 * s, 0xFF000000 | rgb)
        Gfx.StrokeRR(cx.gr, 0.5, 0.5, cx.w - 1, cx.h - 1, 10 * s, Th.c.line2, 1)
    }

    static DrawPal(cx) {
        s := cx.s, gr := cx.gr
        for i, c in this.Cols {
            r := this.PalRect(i, cx.w, cx.h, s)
            Gfx.FillRR(gr, r[1], r[2], r[3], r[3], 7 * s, 0xFF000000 | Integer("0x" c))
            if c = this.hexNow {
                Gfx.StrokeRR(gr, r[1] + 1.5 * s, r[2] + 1.5 * s, r[3] - 3 * s, r[3] - 3 * s, 5.5 * s, 0x99000000, 3)
                Gfx.StrokeRR(gr, r[1] + 1.5 * s, r[2] + 1.5 * s, r[3] - 3 * s, r[3] - 3 * s, 5.5 * s, 0xFFFFFFFF, 1.5)
            } else
                Gfx.StrokeRR(gr, r[1] + 0.5, r[2] + 0.5, r[3] - 1, r[3] - 1, 7 * s, Th.c.line, 1)
        }
    }
}

class ThemeDlg {
    static g := 0, eName := 0, eBg := 0, eAcc := 0, eSide := 0, eCard := 0, eBar := 0, seg := 0, pvCtl := 0
    static cur := 0, lastClick := 0

    static Hex(d, k) => (d && d.HasProp(k) && IsInteger(d.%k%)) ? Format("{:06X}", d.%k%) : ""

    static Field(g, x, y, cap, val, ph) {
        UI.Label(g, x, y, 182, 20, cap, Th.s.dim, "s10 norm", Th.s.card)
        e := UI.Input(g, x, y + 22, 140, 38, val, "Limit7", false, Th.c.card)
        ed := e.edit
        if ph != ""
            SendMessage(0x1501, 1, StrPtr(ph), ed)
        ed.OnEvent("Change", (*) => ThemeDlg.Prev())
        UI.Btn(g, x + 146, y + 22, 36, 38, "", (*) => ThemeDlg.Pick(ed), "g", Th.c.card, "palette")
        return ed
    }

    static Open(d := 0) {
        this.Close(false)
        S := Settings
        isNew := !d
        this.cur := d
        g := Gui("-Caption +Border +Owner" S.g.Hwnd)
        g.BackColor := UI.BG
        g.MarginX := 0, g.MarginY := 0
        W := 430
        H := 640
        this.g := g
        card := g.Add("Text", Format("x12 y12 w{} h{} +0xE", W - 24, H - 24), "")
        Gfx.SetImage(card, Gfx.CardBitmap(W - 24, H - 24, "", ""))
        UI.ToBack(card)
        badge := g.Add("Text", "x24 y22 w36 h36 +0xE", "")
        Gfx.SetImage(badge, Gfx.DialogBadgeBitmap(36, 36, "palette"))
        UI.Label(g, 68, 18, 280, 34, isNew ? "Новая тема" : "Изменить тему", Th.s.hi, "s14 bold", Th.s.card)
        UI.Btn(g, W - 52, 20, 28, 28, "", () => ThemeDlg.Close(), "ghost", Th.c.card, "close")

        UI.Label(g, 24, 56, 200, 20, "Название", Th.s.dim, "s10 norm", Th.s.card)
        e1 := UI.Input(g, 24, 76, 382, 38, isNew ? "" : d.name, "", false, Th.c.card)
        this.eName := e1.edit
        SendMessage(0x1501, 1, StrPtr("Например: Лес"), e1.edit)
        e1.edit.OnEvent("Change", (*) => ThemeDlg.Prev())

        UI.Label(g, 24, 122, 200, 20, "Тип", Th.s.dim, "s10 norm", Th.s.card)
        this.seg := UI.Seg(g, 24, 142, 382, 34, ["Тёмная", "Светлая"], (!isNew && d.kind = "light") ? 2 : 1, Th.c.card)
        this.seg.OnEvent("Click", (*) => ThemeDlg.Prev())
        this.seg.OnEvent("DoubleClick", (*) => ThemeDlg.Prev())

        this.eBg := this.Field(g, 24, 186, "Цвет фона", isNew ? "1E1E1E" : Format("{:06X}", d.bg), "")
        this.eAcc := this.Field(g, 224, 186, "Акцент", isNew ? "4F8CFF" : Format("{:06X}", d.acc), "")
        this.eSide := this.Field(g, 24, 254, "Боковая панель", this.Hex(d, "side"), "авто")
        this.eCard := this.Field(g, 224, 254, "Карточки", this.Hex(d, "card"), "авто")
        this.eBar := this.Field(g, 24, 322, "Шапка и подвал", this.Hex(d, "bar"), "авто")
        UI.Label(g, 224, 344, 182, 38, "Пусто - подбирается сам", Th.s.dim2, "s9 norm", Th.s.card)

        UI.Label(g, 24, 390, 382, 18, "Так будет выглядеть тема", Th.s.dim, "s10 norm", Th.s.card)
        this.pvCtl := g.Add("Text", "x24 y412 w382 h136 +0xE", "")

        btns := [[isNew ? "Создать и применить" : "Применить", () => ThemeDlg.Submit(), "p"], ["Отмена", () => ThemeDlg.Close(), "g"]]
        if !isNew && d.HasProp("edited") && d.edited
            btns.Push(["Сбросить", () => ThemeDlg.Reset(), "g"])
        gap := 8
        bw := Floor((382 - gap * (btns.Length - 1)) / btns.Length)
        for i, b in btns
            UI.Btn(g, 24 + (i - 1) * (bw + gap), 562, bw, 40, b[1], b[2], b[3], Th.c.card)

        UI.ApplyZ(g)
        UI.ShowDialog(this, W, H)
        this.Prev()
        e1.edit.Focus()
    }

    static Close(refocus := true) {
        if !this.g
            return
        ColorPick.Close()
        g := this.g
        this.g := 0
        this.pvCtl := 0
        UI.CloseDialog(g, refocus)
    }

    static Read(quiet := false) {
        bg := LTrim(Trim(this.eBg.Value), "#")
        acc := LTrim(Trim(this.eAcc.Value), "#")
        if !Th.IsHex(bg) || !Th.IsHex(acc) {
            if !quiet
                Toast("Цвета - в формате RRGGBB, например 1E1E1E")
            return 0
        }
        d := {name: Trim(this.eName.Value), kind: (UI.SegGet(this.seg) = 2) ? "light" : "dark"
            , bg: Integer("0x" bg), acc: Integer("0x" acc)}
        if this.cur && this.cur.HasProp("hc") && this.cur.hc
            d.hc := true
        if this.cur && this.cur.HasProp("previousTheme")
            d.previousTheme := this.cur.previousTheme
        for pair in [["side", this.eSide], ["card", this.eCard], ["bar", this.eBar]] {
            k := pair[1]
            v := LTrim(Trim(pair[2].Value), "#")
            if v != "" && !Th.IsHex(v) {
                if !quiet
                    Toast("Цвета - в формате RRGGBB, например 1E1E1E")
                return 0
            }
            d.%k% := (v = "") ? "" : Integer("0x" v)
        }
        return d
    }

    static Prev() {
        if !this.g || !this.pvCtl
            return
        d := this.Read(true)
        if !d
            return
        this.pvCtl.GetPos(, , &w, &h)
        Gfx.SetImage(this.pvCtl, Gfx.ThemeMockBitmap(w, h, Th.Argb(Th.Pal(d)), Th.c.card, d.name))
    }

    static Pick(ed) {
        if !this.g
            return
        ColorPick.Open(ed)
    }

    static Submit() {
        if A_TickCount - this.lastClick < 450
            return
        this.lastClick := A_TickCount
        if Trim(this.eName.Value) = "" {
            Toast("Введи название темы")
            return
        }
        d := this.Read(false)
        if !d
            return
        cur := this.cur
        if cur {
            d.id := cur.id
            if !Th.Save(d)
                return
            this.Close(false)
            Th.Reapply(d.id)
        } else {
            id := Th.AddCustom(d.name, d.kind, d.bg, d.acc, d.side, d.card, d.bar)
            if id = ""
                return
            this.Close(false)
            Th.Choose(id)
        }
    }

    static Reset() {
        cur := this.cur
        if !cur
            return
        if !Th.ResetEdit(cur.id)
            return
        this.Close(false)
        if Th.id = cur.id
            Th.Reapply(cur.id)
        else {
            ThemePage.Refresh()
            Toast("Тема сброшена")
        }
    }
}

class CounterDlg {
    static g := 0, goals := [], done := [], total := 0, week := ""

    static Open() {
        if this.g
            return
        Cfg.CheckDate()
        this.week := Cfg.CurWeek
        this.initialDays := Cfg.Days.Clone()
        g := Gui("-Caption +Border +Owner" Settings.g.Hwnd)
        g.BackColor := Th.s.card
        g.MarginX := 0, g.MarginY := 0
        this.g := g
        this.goals := [], this.done := []
        UI.Label(g, 24, 18, 380, 32, "Счётчик репортов", Th.s.hi, "s14 bold", Th.s.card)
        UI.Label(g, 24, 50, 400, 22, "Норма и выполненные репорты по дням", Th.s.dim, "s10 norm", Th.s.card)
        UI.Btn(g, 408, 20, 28, 28, "", () => CounterDlg.Close(), "ghost", Th.c.card, "close")
        card := UI.Card(g, 24, 86, 412, 400, "Текущая неделя")
        Gfx.SetImage(card, Gfx.CardBitmap(412, 400, "Текущая неделя", "", Th.c.card))
        UI.Label(g, 44, 125, 100, 24, "День", Th.s.dim, "s9 bold", Th.s.card)
        UI.Label(g, 155, 125, 112, 24, "Норма", Th.s.dim, "s9 bold", Th.s.card)
        UI.Label(g, 286, 125, 126, 24, "Сделано", Th.s.dim, "s9 bold", Th.s.card)
        names := ["Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье"]
        loop 7 {
            y := 158 + (A_Index - 1) * 40
            UI.Label(g, 44, y, 108, 32, names[A_Index], Th.s.txt, "s10 norm", Th.s.card)
            this.goals.Push(UI.Input(g, 155, y, 108, 32, Cfg.Goals[A_Index], "Number", false, Th.c.card).edit)
            e := UI.Input(g, 286, y, 108, 32, this.initialDays[A_Index], "Number", false, Th.c.card).edit
            e.OnEvent("Change", (*) => CounterDlg.RefreshTotal())
            this.done.Push(e)
        }
        this.total := UI.Label(g, 44, 452, 350, 26, "", Th.s.hi, "s11 bold", Th.s.card)
        this.RefreshTotal()
        UI.Btn(g, 24, 504, 146, 38, "Отмена", () => CounterDlg.Close(), "o", Th.c.card)
        UI.Btn(g, 290, 504, 146, 38, "Сохранить", () => CounterDlg.Save(), "p", Th.c.card, "save")
        UI.ApplyZ(g)
        UI.ShowDialog(this, 460, 558)
    }

    static RefreshTotal() {
        total := 0
        for e in this.done {
            v := Trim(e.Value)
            if IsInteger(v) && Integer(v) >= 0
                total += Integer(v)
        }
        this.total.Text := "Сделано за неделю: " total
    }

    static Save() {
        Cfg.CheckDate()
        if Cfg.CurWeek != this.week {
            Toast("Неделя сменилась. Откройте настройки счётчика снова")
            this.Close()
            return
        }
        goals := [], done := []
        loop 7 {
            goal := Trim(this.goals[A_Index].Value)
            count := Trim(this.done[A_Index].Value)
            if !IsInteger(goal) || Integer(goal) < 0 || !IsInteger(count) || Integer(count) < 0 {
                Toast("Укажите для каждого дня целые числа от нуля")
                return
            }
            goals.Push(Integer(goal))
            done.Push(Integer(count))
        }
        previous := A_IsCritical
        Critical()
        try {
            for i, original in this.initialDays {
                if Cfg.Days[i] != original {
                    Toast("Счётчик изменился. Откройте настройки снова")
                    this.Close()
                    return
                }
            }
            oldGoals := Cfg.Goals, oldDays := Cfg.Days, oldDay := Cfg.Day, oldWeek := Cfg.Week
            Cfg.Goals := goals
            Cfg.Days := done
            Cfg.Day := done[Cfg.WD()]
            Cfg.Week := 0
            for count in done
                Cfg.Week += count
            if !Cfg.SaveCounter() {
                Cfg.Goals := oldGoals, Cfg.Days := oldDays, Cfg.Day := oldDay, Cfg.Week := oldWeek
                return
            }
        } finally Critical(previous)
        Overlay.Update()
        this.Close()
        Toast("Счётчик сохранён")
    }

    static Close() {
        if !this.g
            return
        g := this.g
        this.g := 0
        UI.CloseDialog(g)
    }
}

class FirstRun {
    static g := 0, male := 0, female := 0, goal := 0, dis := 0, disGA := 0, disZGA := 0

    static Show() {
        if IniRead(INI_FILE, "InitialSetup", "Complete", 0) = 1
            return
        Settings.g.Opt("+Disabled")
        g := Gui("-Caption +Border +Owner" Settings.g.Hwnd " +AlwaysOnTop")
        g.BackColor := UI.BG
        g.MarginX := 0, g.MarginY := 0
        this.g := g

        head := g.Add("Text", "x0 y0 w650 h44 +0xE +0x100", "")
        Gfx.SetImage(head, Gfx.HeadBitmap(650, 44))
        minFn := (*) => Settings.g.Minimize()
        clsFn := (*) => ExitApp()
        bMin := UI.Btn(g, 560, 0, 40, 43, "", minFn, "min", Th.c.bar)
        bCls := UI.Btn(g, 600, 0, 36, 43, "", clsFn, "close", Th.c.bar)
        UI.Drag(head, g, [[bMin, minFn], [bCls, clsFn]])
        UI.ToBack(head)

        UI.Label(g, 24, 62, 602, 34, "Обязательная первоначальная настройка", Th.s.hi, "s16 bold")
        UI.Label(g, 24, 99, 602, 44, "Укажите данные для работы биндера. После сохранения их можно изменить в настройках.", Th.s.dim, "s10 norm")

        UI.Card(g, 24, 156, 602, 102, "1. Пол персонажа")
        gender := []
        this.male := UI.Radio(g, 42, 202, 140, 42, "Мужской", Cfg.Gender = 1, gender, "male")
        this.female := UI.Radio(g, 194, 202, 140, 42, "Женский", Cfg.Gender = 2, gender, "female")

        UI.Card(g, 24, 270, 602, 92, "2. Дневная норма")
        this.goal := UI.Input(g, 42, 311, 140, 36, Cfg.Goal, "Number", false, Th.c.card).edit
        UI.Label(g, 194, 314, 150, 28, "репортов", Th.s.dim, "s10 norm", Th.s.card)

        UI.Card(g, 24, 374, 602, 146, "3. Discord")
        UI.Label(g, 42, 413, 175, 22, "Ваш Discord", Th.s.dim, "s10 norm", Th.s.card)
        UI.Label(g, 237, 413, 175, 22, "Discord ГА", Th.s.dim, "s10 norm", Th.s.card)
        UI.Label(g, 432, 413, 175, 22, "Discord зГА", Th.s.dim, "s10 norm", Th.s.card)
        this.dis := UI.Input(g, 42, 439, 175, 36, Cfg.Dis, "", false, Th.c.card).edit
        this.disGA := UI.Input(g, 237, 439, 175, 36, Cfg.DisGA, "", false, Th.c.card).edit
        this.disZGA := UI.Input(g, 432, 439, 175, 36, Cfg.DisZGA, "", false, Th.c.card).edit

        UI.Label(g, 24, 528, 602, 24, "Биндер создаёт папку resourcesAHK с файлом Settings.ini для сохранённых настроек.", Th.s.dim, "s9 norm")
        UI.Btn(g, 198, 554, 254, 42, "Закрыть и сохранить", () => FirstRun.Save(), "p")
        UI.ApplyZ(g)
        UI.Frame(g)
        g.OnEvent("Close", (*) => ExitApp())
        g.OnEvent("Escape", (*) => ExitApp())
        Hover.Start(g)
        g.Show("w650 h610")
    }

    static Save() {
        if !UI.TogGet(this.male) && !UI.TogGet(this.female) {
            this.Error("Выберите пол персонажа.")
            return
        }
        goal := Trim(this.goal.Value)
        if !IsInteger(goal) || Integer(goal) < 1 {
            this.goal.Focus()
            this.Error("Укажите дневную норму числом больше нуля.", this.goal)
            return
        }
        discord := [Trim(this.dis.Value), Trim(this.disGA.Value), Trim(this.disZGA.Value)]
        fields := [this.dis, this.disGA, this.disZGA]
        for i, value in discord {
            if value = "" {
                fields[i].Focus()
                this.Error("Заполните все три поля Discord.", fields[i])
                return
            }
        }
        Cfg.Gender := UI.TogGet(this.male) ? 1 : 2
        Cfg.Goal := Integer(goal)
        loop 7
            Cfg.Goals[A_Index] := Cfg.Goal
        Cfg.Dis := discord[1]
        Cfg.DisGA := discord[2]
        Cfg.DisZGA := discord[3]
        try {
            Cfg.Save()
            IniWrite(1, INI_FILE, "InitialSetup", "Complete")
        } catch as e {
            this.Error("Не удалось сохранить настройки: " e.Message)
            return
        }
        Hover.Stop(this.g)
        Hover.RemoveGui(this.g)
        UI.Forget(this.g)
        this.g.Destroy()
        this.g := 0
        Settings.g.Opt("-Disabled")
        Settings.ApplyFirstRun()
        WinActivate("ahk_id " Settings.g.Hwnd)
        Updater.StartCheck()
    }

    static Error(message, focus := 0) {
        TrgPrompt.Open("Первоначальная настройка", message, "Понятно", "set", 0, false, this.g, () => (focus ? focus.Focus() : 0))
    }
}

class StaticScanner {
    static history := []

    static Remember(id) {
        for i, old in this.history {
            if StrCompare(old, id) = 0 {
                this.history.RemoveAt(i)
                break
            }
        }
        this.history.InsertAt(1, id)
        if this.history.Length > 20
            this.history.Pop()
    }

    static Copied(value, pid, msg, hwnd) {
        ; The leading 1 preserves zeroes when an ID travels as a window message.
        if hwnd = A_ScriptHwnd && pid = this.worker && RegExMatch(value, "^1[0-9]{1,7}$")
            this.Remember(SubStr(value, 2))
    }

    static worker := 0, signal := 0, done := 0, returnToMenu := false

    static FromMenu() {
        this.returnToMenu := true
        Settings.Hide()
        SetTimer(() => StaticScanner.Open(), -200)
    }

    static FromGame() {
        if game := GameActive()
            this.Open(game)
    }

    static RestoreMenu() {
        if !this.returnToMenu
            return
        this.returnToMenu := false
        Settings.Show("scanner")
    }

    static FocusFailed(w, pid, msg, hwnd) {
        if hwnd = A_ScriptHwnd && pid = this.worker
            Toast("Сканер не получил фокус. Попробуйте оконный режим GTA5 без рамки.")
    }

    static WaitForClose(started) {
        if !this.returnToMenu || DllCall("WaitForSingleObject", "ptr", this.done, "uint", 0) = 0 {
            SetTimer(, 0)
            this.RestoreMenu()
            return
        }
        if A_TickCount - started < 12000
            return
        hwnd := DllCall("GetPropW", "ptr", A_ScriptHwnd, "str", "MJScannerReady", "ptr")
        if hwnd && DllCall("IsWindowVisible", "ptr", hwnd)
            return
        SetTimer(, 0)
        ; Cancel a pending desktop capture before restoring the binder.
        DllCall("RemovePropW", "ptr", A_ScriptHwnd, "str", "MJScannerTarget", "ptr")
        DllCall("ResetEvent", "ptr", this.signal)
        this.RestoreMenu()
        Toast("Сканер не открылся за 12 секунд. Попробуйте оконный режим GTA5 без рамки.")
    }

    static Open(game := 0) {
        pid := DllCall("GetCurrentProcessId")
        name := "Local\MJBinderScanner-" pid
        try {
            DllCall("RemovePropW", "ptr", A_ScriptHwnd, "str", "MJScannerReady", "ptr")
            ; Only an explicit menu request may capture outside GTA.
            if !DllCall("SetPropW", "ptr", A_ScriptHwnd, "str", "MJScannerTarget", "ptr", game ? game : A_ScriptHwnd)
                throw OSError()
            for k in ["side", "card", "line2", "hi", "dimL", "acc", "accH", "onacc", "hoverFill", "sel", "accL"]
                if !DllCall("SetPropW", "ptr", A_ScriptHwnd, "str", "MJScanner_" k, "ptr", Th.c.%k%)
                    throw OSError()
            if !DllCall("SetPropW", "ptr", A_ScriptHwnd, "str", "MJScannerFlags", "ptr", 32 | Cfg.ScannerFlags)
                throw OSError()
            if !this.signal {
                OnMessage(0x8051, ObjBindMethod(this, "Copied"))
                OnMessage(0x8052, ObjBindMethod(this, "FocusFailed"))
                this.signal := DllCall("CreateEventW", "ptr", 0, "int", 0, "int", 0, "str", name, "ptr")
            }
            if !this.done
                this.done := DllCall("CreateEventW", "ptr", 0, "int", 1, "int", 0, "str", name "-done", "ptr")
            if !this.signal || !this.done || !DllCall("ResetEvent", "ptr", this.done)
                throw OSError()
            if !this.worker || !ProcessExist(this.worker) {
                ; Load the embedded renderer only on demand. No screenshots or history on disk.
                EnvSet("MJScannerFont", UI.Font)
                EnvSet("MJScannerSource", A_ScriptFullPath)
                EnvSet("MJScannerParent", pid)
                EnvSet("MJScannerWindow", A_ScriptHwnd)
                EnvSet("MJScannerEvent", name)
                cmd := "$ErrorActionPreference='Stop';"
                    . "$source=[IO.File]::ReadAllText($env:MJScannerSource);"
                    . "$code=($source -split '(?m)^// MJScannerSource\r?$',3)[1];"
                    . "$p=New-Object System.CodeDom.Compiler.CompilerParameters;$p.GenerateInMemory=$true;"
                    . "$p.ReferencedAssemblies.AddRange([string[]]@('System.dll','System.Core.dll','System.Drawing.dll','System.Windows.Forms.dll','System.Runtime.WindowsRuntime.dll'));"
                    . "$runtime=Join-Path $env:windir 'Microsoft.NET\assembly\GAC_MSIL\System.Runtime\v4.0_4.0.0.0__b03f5f7f11d50a3a\System.Runtime.dll';"
                    . "[void]$p.ReferencedAssemblies.Add($runtime);"
                    . "foreach($n in 'Foundation','Graphics','Media','Globalization','Storage'){[void]$p.ReferencedAssemblies.Add((Join-Path $env:windir ('System32\WinMetadata\Windows.'+$n+'.winmd')))};"
                    . "$a=(New-Object Microsoft.CSharp.CSharpCodeProvider).CompileAssemblyFromSource($p,$code);"
                    . "$t=$a.CompiledAssembly.GetType('ScannerWindow');$t::Run([int]$env:MJScannerParent,$env:MJScannerEvent)"
                Run('"' A_WinDir '\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -NonInteractive -Command "' cmd '"', , "Hide", &worker)
                this.worker := worker
                SetTimer(() => StaticScanner.Check(), 2000)
            }
            DllCall("AllowSetForegroundWindow", "uint", this.worker)
            if !DllCall("SetEvent", "ptr", this.signal)
                throw OSError()
            if this.returnToMenu {
                started := A_TickCount
                SetTimer(() => StaticScanner.WaitForClose(started), 100)
            }
        } catch {
            this.RestoreMenu()
            Toast("Не удалось открыть сканер статиков")
        }
    }

    static Check() {
        if this.worker && ProcessExist(this.worker)
            return
        SetTimer(, 0)
        this.worker := 0
        this.RestoreMenu()
        Toast("Сканер недоступен. Проверьте Windows PowerShell и компоненты OCR.")
    }
}

/*
// MJScannerSource
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using Windows.Media.Ocr;
using Windows.Graphics.Imaging;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using System.Linq;
using System.Windows.Forms;
using System.Threading;
using System.Threading.Tasks;

public class Hit {
    public string Id;
    public Rectangle Box;
    public double Score;
    public Hit(string id, Rectangle box, double score) { Id=id; Box=box; Score=score; }
}

public class Scan {
    // Normalized WH samples, 3x9 for 1 and 5x9 for other glyphs.
    class Glyph {
        public char Digit;
        public double[] Weights;
        public Glyph(string s):this(s[0],s.Skip(1).Select(c=>(double)(c-'0')).ToArray()) {}
        public Glyph(char digit,double[] weights) {
            Digit=digit;
            Weights=weights;
            double avg=Weights.Average();
            double len=Math.Sqrt(Weights.Sum(v=>(v-avg)*(v-avg)));
            for(int i=0;i<Weights.Length;i++) Weights[i]=(Weights[i]-avg)/len;
        }
    }
    static readonly Glyph[] Samples=(
        "#112131353525756266662535436473586852636214231 #131222435337585374733626248482676634544222222 " +
        "#212112354525555467761636316263677763636234332 #212113262634646367671545325454486863626124141 " +
        "#213232364525867266762546247685275632534222121 #214141263625767256651545337574375842636213131 " +
        "#222122152512636377671545324453586863737335352 #222122253613646258581363623545477772545324342 " +
        "#222232171614747266662454435665476862536314141 #222232243422546258782272713626368782555523443 " +
        "#223222122322445238693273643636378883455433333 #223232154514757247572263625757267671445444322 " +
        "#223332263725868146471364636767265652535312121 #231321627147474575743535146451777726252141412 " +
        "#232212263623736267671454434554476861636223232 #232222234322364237882254622546258792374632534 " +
        "#334122363524757167662345446665374842635222023 #423222252513626268771545415453577872636215251 " +
        "#443233344633767227571273525878246652343322222 #444234262612626267670445324443586862626235251 " +
        "0111111477337344363441834636345473463735524773 0133235666254371642726427163271632725327255562 " +
        "0146413747336163351633616345173361633616337672 0146622726436154261543615536154370552616427663 " +
        "0167622616427155261553715526155361552626416752 0222222666227363271642726427164271643736326573 " +
        "0255424646255172551725517255172541725527247562 1120753764552551450462554545 " +
        "1122266364461462377133362385 1134376372371373276132462376 " +
        "1143576375155055165165155155 1243474374164264164164164164 " +
        "1245374361373385371361276134 1253685265155164164164165355 " +
        "1342573472372272372372372372 1342673473273272272272273273 " +
        "1353672272272372363372272374 1353672373272273372273272273 " +
        "1353673273273273273273263253 1363673163273163363163273264 " +
        "1364584263065164164164164264 1462583372272272372372372363 " +
        "2122114774355565534741255115732463135511568655 2234423767338274251742147323652275223822237644 " +
        "2244414767256382342832147315641374125622257663 2256225666264372424733366326622561036411267762 " +
        "2266314647354373313732465137613562135512358872 2266423757246382224722285127422572225854335543 " +
        "2355216565374374214631274226613661157402367753 2366524646344382223721366136622572234522357772 " +
        "2377614537344273313712365226522462225522267772 2467325657564462214611374136522662226422177763 " +
        "2478416546153470325512573247414652266543156651 2567336464571555116411562146301731268432566643 " +
        "2576426556173462225522464237522652127422177752 3122123774165562533721365223752324725447257762 " +
        "3133314767446274332731357222572222735617347573 3166723726535155123632268222254261552736426673 " +
        "3212224874664462434722365213751323726447147752 3223223666337474361732257223672232732627327672 " +
        "3232322576227364452642248322473232642826427673 3257732726425164223733267412164382642737424652 " +
        "3322223775555372433722366123661332716537147762 3344344775363382214611374123553422836436157763 " +
        "3355117464381463214531574302543405637255376743 3467455546253371125622475121372633715547146731 " +
        "3476525546353361125611465112472733715657236631 4137522475216642275424555364551769732255222342 " +
        "4214421276215652166643655254561655735577301552 4214532167322672245731637327273375753448521263 " +
        "4215522277214662265722637255462666733357211462 4222112275113762266521656147562666734577342552 " +
        "4222122274224842167413674154642645537686522642 4223222265223861256622666236562664625678322552 " +
        "4223222375115751276423664263542735527677521641 4223222473226832367324574273732727426686222732 " +
        "4223322266213761266612756145461645616677422562 4223522266322672245722637236272463744667521272 " +
        "4223732257322673245742647326274475752337411163 4224222475315753176424564254551745616687222541 " +
        "4224322484216742377424464273542746535486211542 4224513267223672255722637246272564735667422272 " +
        "4225312375126751275424555263551746526677222542 4225722377224672264722637245462666852336222352 " +
        "4226332385226752276443655454541778713255121432 4226622377125671165613636244371666733356222462 " +
        "4312222373224852166522755245552745526787322452 4322222652237722467226572274623647227783325632 " +
        "4323322375214851266512755245551645616677322552 4323422257222672336722637236272463734659533363 " +
        "4324422276314762266612746245461656724467322462 4324523277123672254712627236272564734448332272 " +
        "4325322385115851276522754155551756624566222541 4333221474226735367234572163732737325495512633 " +
        "4335532267323681255732637317372466842137122333 4335622367233672154722727236272576742247322262 " +
        "4336312384216752175534555163542778733355222432 4336633277224672154722637245262566842236322252 " +
        "4433314366153771355711637136371454724568333462 4435312484226843377414654163641779642254423422 " +
        "4445432376224762166622756246471568851246222232 5133324766236221472314768234264231744527447573 " +
        "5222221677327432273222868235364242553736528573 5223117752272223743227574331544305548254476754 " +
        "5255522754227211385513757313164341643626437672 5256541753318322186632546412155172551756325663 " +
        "5333226764272103733137675341464314638156366743 5333245764463135654226667022272303647246457752 " +
        "5333325764272124754237675131461413647255476742 5377733632227221376723536313154352553737425652 " +
        "5456317542272013855237474330453414537155376743 5477525522255212677604437222283532856556126532 " +
        "5576525522364213677415346211272632746556335621 5577625522255221576624437222271632716547236741 " +
        "5676336322573212767415355121451625517355157632 6245246463271432833127673481436725376572213412 " +
        "6255314646155172552315766255271541725527247561 6257513636235173453303766236163351733626227672 " +
        "6266215447163353643216665163372622726436236750 6277415536254161565315656154271551714647125541 " +
        "6312223783555461633415653156561533715436147651 6345423746246162374413857337182361712767313422 " +
        "6366425537164271553225766154271542715427147661 6467216255281342744227564371452714526355256631 " +
        "7223226787422656237352563326432273231942628335 7332226787423566237352362225522274252832528326 " +
        "7333227785334743247232743328333382334823347233 7333326886222743338332573427433283342833438333 " +
        "7344433779632374225732274233823338233482234722 7365634578522664227422383225722266222752237522 " +
        "7365722358220563539344471415634175341753426435 7366643557632282325623283333832338223472234723 " +
        "7366733558322664328343392215622266232652324422 7368862327433362235633273322923438123372324633 " +
        "7377863226643372334624264242833338133382344733 7467852337532372226522383333822348332472245732 " +
        "7566625577322652237312661227424283252832537322 7566634567221744447352562417532183321823227332 " +
        "7577723358332734337233552427423283342833328233 7578843357423653238232472326522174342842326432 " +
        "8122232577217355172541646326573172543725526574 8145513746335064361631657237363450643616327663 " +
        "8146512726436154163441657227354370453624516672 8146522736437054271541667226354370453625525672 " +
        "8156613625436155262531758326254460462625416672 8222222666227364271631747227463373643625426573 " +
        "8233215655363272632714555155551632717327256461 8233323767236172351423765246372361823527236562 " +
        "8235411756418245262441667316354271362724515773 8244423757246173362632657227372451634516237571 " +
        "8245522645327145272452757326354370362714416673 8246502636428154362641677227255371552746425452 " +
        "8255216455172361623615565164552712647136456652 8266623626336063163632847226264460543637415551 " +
        "8267613526345063262622758135153440633525326671 8333432666417145172551656416563271351724526564 " +
        "8456316346271261633525665163452712627236256651 9121122764245373452734547237772223724447237752 " +
        "9121225672273532715427464266843225427364356732 9132106664372542814537345366752115416145475643 " +
        "9156522627427154361642747504464131543616417662 9222125663164542714517255166844215465245566631 " +
        "9222222666236362361733747326672232723727336662 9232223566236362462723627236682223723617336572 " +
        "9233214666264372632826436146681123615327256562 9245523746337273361732858223282362733757323431 " +
        "9255414656255172541724647136571222725527247561 9255514637255172451724647224572231824526236662 " +
        "9333227673272542716527354266852215526155165632 9366525527254171541724657223372331714536236651 " +
        "9465333656245271453713767223374453743766113321 "
    ).Trim().Split(' ').Select(s=>new Glyph(s)).ToArray();
    // Extra samples for thin strokes and reflected light. Use only with a matching hash.
    static readonly Glyph[] Fine=(
        "#212212334324463365742526248573375633533132221 " +
        "4213312265214752155523645145452667731245212331 " +
        "8134312647327163261631757126263361532646313331 " +
        "0134423556436344372341623436234363343555412442 " +
        "9144213655344363443633656223461333623555314421 " +
        "9133313655235272361712657113270241723645213331 " +
        "9134312646327173171631657304373251732646313432 " +
        "#112221243422657236561162634847247563354432222 " +
        "3155513636235172112711266122372351632737224541 " +
        "5145512742126211176621625422264371542646314541 " +
        "3135521645516245211444146343255462453645513552 " +
        "0256313637245172451713517255272352734647115531 " +
        "3155402736326163112622166123273361531646314541 " +
        "0036523545437234262341722437235363353544413544 " +
        "#655455665657787576755747468686676756656666567 " +
        "2667537456463664646555674567566766758655467755 " +
        "8366642735538246274642767428245382463756535563 " +
        "6366623626346243365523747336164362643646425552 " +
        "#211221234522446337572363524756146552344322211 " +
        "9133233655244362443613656114473332653655113422 " +
        "4344442365223742155511644135452566741245122332 " +
        "4433432256322761155711546126351476821236122241 " +
        "1333355155135135135235135123 " +
        "6244343755335362354233755245271352713645113321 " +
        "#433333344434767327272362636868246453344433322 " +
        "3165631625534155214631147312155161551746423442 " +
        "6365614526145141476514637245171451713647224431 " +
        "6156651633617223166632744617237163362555612441 " +
        "2265623626224072122711264126512371123734124542 " +
        "9256652633626336163461476621246253371555523443 " +
        "7366722236222643227232452315433163332633324333"
    ).Split(' ').Select(s=>new Glyph(s)).ToArray();
    static readonly Glyph[] FineHash=Fine.Where(g=>g.Digit=='#').ToArray();
    static readonly Glyph[] FineDigits=Samples.Concat(Fine).Where(g=>g.Digit!='#' && g.Digit!='1').ToArray();
    static readonly Glyph[] FineOnes=Samples.Concat(Fine).Where(g=>g.Digit=='1').ToArray();
    static readonly Glyph[] Hash=Samples.Where(g=>g.Digit=='#').ToArray();
    static readonly Glyph[] Ones=Samples.Where(g=>g.Digit=='1').ToArray();
    static readonly Glyph[] Digits=Samples.Where(g=>g.Digit!='#' && g.Digit!='1').ToArray();

    static byte[] Pixels(Bitmap img) {
        var bits=img.LockBits(new Rectangle(Point.Empty,img.Size),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
        try {
            var bytes=new byte[img.Width*img.Height*4];
            Marshal.Copy(bits.Scan0,bytes,0,bytes.Length);
            return bytes;
        } finally { img.UnlockBits(bits); }
    }

    // Overhead names use a shorter, wider font than WH. Each sample represents one glyph.
    class TagFont {
        public int Width,Height;
        public Glyph[] Hash,Digits;
        public TagFont(int w,int h,string data) {
            Width=w; Height=h;
            var samples=data.Split(' ').Select(s=>new Glyph(s)).ToArray();
            Hash=samples.Where(g=>g.Digit=='#').ToArray();
            Digits=samples.Where(g=>g.Digit!='#').ToArray();
        }
        // Preserve subpixel stroke positions when the game shrinks the font.
        public TagFont(TagFont source,int w,int h) {
            Width=w; Height=h;
            Hash=Reduce(source.Hash,source.Width,source.Height);
            Digits=Reduce(source.Digits,source.Width,source.Height);
        }
        Glyph[] Reduce(Glyph[] glyphs,int w,int h) {
            var result=new List<Glyph>();
            foreach(var glyph in glyphs)
                foreach(double dy in new[]{-0.35,0.0,0.35})
                    foreach(double dx in new[]{-0.35,0.0,0.35}) {
                        var values=new double[Width*Height];
                        for(int y=0;y<Height;y++) for(int x=0;x<Width;x++) {
                            double sx=Math.Max(0,Math.Min(w-1,(x+0.5)*w/Width-0.5+dx));
                            double sy=Math.Max(0,Math.Min(h-1,(y+0.5)*h/Height-0.5+dy));
                            int i=(int)sx,j=(int)sy;
                            int right=Math.Min(i+1,w-1),bottom=Math.Min(j+1,h-1);
                            var a=glyph.Weights;
                            double f=sx-i,g=sy-j;
                            values[y*Width+x]=(1-g)*((1-f)*a[j*w+i]+f*a[j*w+right])
                                +g*((1-f)*a[bottom*w+i]+f*a[bottom*w+right]);
                        }
                        result.Add(new Glyph(glyph.Digit,values));
                    }
            return result.ToArray();
        }
    }
    static readonly TagFont[] Tags={
        new TagFont(5,5,
            "#1266227981073415994145611 #1625149780335008692064401 #2073507896154713877326531 " +
            "#2634349942557119891176305 #3443523767137712689315550 #4168045993167513886224226 " +
            "02696436266560495624739584 02896067283752747517339592 10692614826019131183703726 " +
            "11371527902117122180111717 11590834916217162370253414 11790624814118011191121803 " +
            "11981835824129002181113811 22885010091102700462159851 25968252272347604962248751 " +
            "26875330462226523751289855 26883120460115421760689641 28685310843257254951676634 " +
            "30498423027406833015726459 30787201265126910027416676 32797112364256821039246574 " +
            "33647622275238932305748885 37777011281178501128265391 37881601729379071053078824 " +
            "38787120472097500137272682 41176105570263606879311380 41392226622456404576123211 " +
            "50487636311168851010934449 52944229451186861103829795 59786292201788901009354583 " +
            "65763271102946507017355733 72689751262334703265162733 74888422372125511262115401 " +
            "81764926629028863731816868 82587846437049865731926867 82869427483086842738514764 " +
            "83879237164189904516548873 85778375073389707517475484 85979466074298916616476375 " +
            "87668081181688407227193391 90968117264176950347215451 94762180274744922347045741 " +
            "96776090170686910228047750 97970270651856613355276920"),
        new TagFont(5,6,
            "#007171697806362273815787243511 #012451386901735136652747306240 #016160496805583182916998443623 " +
            "#133624978416441679527362042222 #135533969426350688626362051412 #142513976146810748028541144001 " +
            "#153512967034610868136441155432 #315241297605894174702895246556 #762628437570748417152789545163 " +
            "0587819106580138712299005657682 1159333693102731108311183111732 1194287945705448064050650222115 " +
            "1359820798232562526824267223443 1598045585955669657578474395573 1629520895313761437622564365762 " +
            "2168750302765436832732472037976 2531835707294562447364952356452 2598203057311571149106911477760 " +
            "2686113156010651047016721189863 2698702009221380148205932257652 2776832106520274126623752079875 " +
            "3476871215602995212574636925863 3786952015724683124763113878796 3896021081216811148122092277512 " +
            "4015961367516536473694659810155 4026911448026192585852239321152 4116810638136081753845459410072 " +
            "4146223690053701738334594321411 4156123781562803649134584622612 4159402684263641968804486011431 " +
            "4167414555063450968831265210333 4203770166803527182382879910027 4206881576706458485684658911257 " +
            "4214802179115381283932449321151 4215611348016071531626759510162 4459513746062452858942446176236 " +
            "5787636632269895120565537736852 5787757511079985321583204968886 5887317101095610303733037367821 " +
            "6157663730219779391060843812564 6166753820138688470170843902663 6438872744409665295472831615888 " +
            "6447872653308566394563641534768 6586749211196874933579305758784 7323808355481928656382828425394 " +
            "7366790104711184114700184102811 7466891207521392217611292025721 7587981106632383225721194423814 " +
            "7768121571206412191226412253232 7788922039011751018120561205222 8369863823828676376754703828788 " +
            "8440783627728993651588647765755 8588927509338871853938537436652 8596796502828896483668502938987 " +
            "8698218257477835957508168067621 8798077165285912858225175099822 8887858317667774676749306687696 " +
            "8986948206668792864848106688786 9379835603847379155581345615752 9468844723857059188671213937884 " +
            "9696126054162572757402264367402 9788417127193492454812346146530 9877637116491066597661015476773"),
        new TagFont(6,7,
            "#150603173811787633627347959357574453454686 #237440378870274820274711899821758212736242 " +
            "#323544225564159795026350266861283821262511 #331312313442328695117350256751173621162513 " +
            "#515671359895237461236540488971274821264524 #750539603869504865404461259897216351315530 " +
            "0056621564561720092912092821092560380269822 0188962381483561293551194461293283683059932 " +
            "0378852583493851185932176850194562382189860 1126232369331359314108227219158218244228222 " +
            "1163377793010363553273551364553364527564637 2069892122175211184121682114821049632179995 " +
            "2186870021492111581114830039511188551277772 2258750141073335082663472624724278212589985 " +
            "2286871021582111671114832049413298542387872 3778602300850211731279715320664320755799746 " +
            "4222672215791228381163281486584253594011271 4323531217950046650271450684972446771221551 " +
            "5097760092111096840163492121293274691258741 5165763194331094221287884131155242166268963 " +
            "5198880294110196740175482211165263383149961 5398861382221386730375781222381454681389940 " +
            "5466652574431552221588860120292232280389851 6147641473432742210877760640281651290278741 " +
            "6237773276232382321397775372058273157047973 6268883385342573332587794581067372276169972 " +
            "7258897502273522380332670222951304931606723 7488884222393222580121931115710018511147101 " +
            "7667708017437029228058107176112292226361425 7899941100924634713618532639244385547394774 " +
            "8257874184266184166138972183057293057058974 8588610811843632733688523722842721752799743 " +
            "8869415506515968215959215405605849515786126 9396952661481583692299792122581375960278622 " +
            "9578511621551720461765691445472322663798624 9687921852650862671498771022660455931388512 " +
            "9787812841740852761598761222750555922488413 9867707723927834933797934223928657708576213"),
        new TagFont(7,8,
            "#12729012586915277961217491003969311788742285731338252254 " +
            "#22736302585850367674026465103748522898972256572228473131 " +
            "#31373912266570269797323948202574721588885349474324727222 " +
            "#31554602475761258695213748112766623698984238371115646131 " +
            "029888105823843761286176118807612871681385139679221588424 " +
            "106971354887135237713501771351177135117713511771352177145 " +
            "117941885794042239512112952212295114329403832941884273277 " +
            "159706978861861466285116707951670277167012226705752561388 " +
            "206978931231195221129515216833314851214861113973211799885 " +
            "238778602412691121169123138602227820126841216951114997772 " +
            "249779512301791111179122138611117812027831216930014997771 " +
            "287587042005913100590320285040286115188202669422149988811 " +
            "288795084117704111861221494131486121386110299654088888617 " +
            "288797024215915211691631385071377117277210689755137888721 " +
            "296795073229629222962932693182585224496223298433149988604 " +
            "319869810422491112258122599304235771222238217324921788961 " +
            "398698103213914011480204994100246721011283173239316889612 " +
            "422246622136771225667114544712654572376568424346840112461 " +
            "432344312157740135764015445404744651575786244567612213541 " +
            "539887703932210393431039888603743692222249434225944987981 " +
            "598777029622205975630589898124424940222386065359305889510 " +
            "617978703941221482541158899605942692481149328426821598951 " +
            "725788975123474522247143236603325750222674131377316147523 " +
            "747888742333583222367112247411125621114651001663111464101 " +
            "825688641754466175336614666641466564175225727533670479864 " +
            "858874108325633732563366665336656533732574274256427998643 " +
            "938878405822680682149349426942798794024459302227812877940 " +
            "938878405822780672259359337943899794134369312127813878930 " +
            "959785137504922740393178579411665931011492246586033776114 " +
            "959789317722850771177169449722786772022286114249404888611 " +
            "978687129623830952285288469624776862222394044368114888302 " +
            "988695058326912832594296479425776942222692144486036887205"),
        new TagFont(7,9,
            "#426547123736504898983366584226457134758623898974366571217465242 " +
            "0046652145555416432462831038292213828311382742147146335512589622 " +
            "0178985237546734732583563148355214844631483364368326567630489732 " +
            "1114891103899130677914012691421169124216920522692032269212326921 " +
            "2058988213434742221375211247412147721135631125762204886431689985 " +
            "2177786003346721113672112466111366200267411158743117876512677762 " +
            "3488896145337911222590424576052898405233780222259155336915888851 " +
            "4222466221367712256671236557115434713765673365568424336830112461 " +
            "4323443121477401257740145554026334405756762565786244467612213541 " +
            "5088775008532210864421076664115446821322583243368226667712578631 " +
            "5155675317644321863321176443227788741433465232136624434652579853 " +
            "6115888604962340692111078476317876882682159168114904942690169885 " +
            "6127888516853432972221296576229866962962277096226806843871378884 " +
            "6148887217733412931110485674059757834941385383127618624841488872 " +
            "7257889742345745222462532356033246602225751312673141377326147523 " +
            "7478887433446832223672222466012157311136610115641102663111464101 " +
            "8256886416644661753366166446513698621653366275225727533660479864 " +
            "8588741074356327325633654553368874237445632732574274356427998643 " +
            "9116989612953591483128149413811886792047758201113920433682178895")
    };
    // Four-row glyphs sampled after downscaling complete frames. A bright background
    // can flatten the lower hash stroke, so require a stronger shape match instead.
    static readonly TagFont LowContrast=new TagFont(4,4,
        "#0597067539851751 #1296057827871763 #1756267267914540 #2764479268907850 #4852575198406413 " +
        "#6672797179408730 11691229040801181 11694129220840284 12691128011902180 12974257123701471 " +
        "12986067405870676 13923163106210527 13924392107210726 14926172307211613 23447103704733984 " +
        "23463015307527952 23564104503525973 24563105405526962 32375049200556894 33227115911052688 " +
        "34681267003714592 35686079503767678 36787047705864459 37697157607765378 40481267178942483 " +
        "41571446177910160 53943297702263988 54841397502383897 55651476401092347 59751854054933284 " +
        "82639066725272759 83619066744073759 85868462638569408 87593679074828485 87693536156807154 " +
        "87774299054529456 88690747076707291 89471866073619272 94442802922491473 97451957344636760 " +
        "97453839424815750 98840757266727960 " +
        "#0231198627505450 #0251599248517640 #0855278366907952 #1432396267407613 #1640977087326701 " +
        "#2154079617731752 #2972285088626632 #3490288039602315 #6991573088326544 #9344905742443564 " +
        "#9350829534142893 05675810991097328 07675903880297466 10919151605035314 11344396122502356 " +
        "11625771905083417 11947185706570759 13481069251726172 13934074426444635 14918281708051806 " +
        "15921492509380936 16904576956688655 17649472828082718 17949375916051405 22453434163504941 " +
        "22751105303513971 23741116105435952 24075707665497717 25656045357079525 26793337249336850 " +
        "27873064569178745 28986638176807843 30486395313977944 32373089233845874 32684028412844895 " +
        "36894028505954386 40060068039821382 40570347164933392 40770456083715792 41388054737592569 " +
        "41392066365764587 41861656096823574 42953486069924423 42963665488902450 47681366084941582 " +
        "53964295436582308 55630665123744693 56751653135581009 58301669021744663 58971764045854277 " +
        "62751854091374556 63651644092363545 64765732495657076 64774622195636054 64872843094758365 " +
        "65772943094848374 68652844096938183 73370845676494565 74593136207411822 80537054814460859 " +
        "82089459566849393 82794178426740565 85562994056638745 85672198073633552 85885589056817494 " +
        "87184697072856864 87875937287708271 88370996084718976 88390757274728092 91971176503731431 " +
        "93620807443914660 93756474904580454 94766521908690467 96976705273841165 97552739044804532 " +
        "97601554166517921 99573906568864473");

    static readonly TagFont[] SmallTags={
        LowContrast,
        new TagFont(Tags[1],4,4),new TagFont(Tags[1],4,5),
        new TagFont(Tags[2],5,5),new TagFont(Tags[2],5,6),
        new TagFont(Tags[3],5,6),new TagFont(Tags[3],6,6),new TagFont(Tags[3],6,7)
    };

    static IEnumerable<Hit> CompactTags(byte[] gray,int w,int h,int[] patch) {
        foreach(var font in SmallTags) {
            int cw=font.Width,ch=font.Height;
            bool faint=font==LowContrast;
            var strip=new byte[ch*72];
            for(int y=0;y<=h-ch;y++) for(int x=0;x<=w-2*cw;x++) {
                int p=y*w+x;
                int a=gray[p+(ch-2)*w+1],b=gray[p+(ch-2)*w+cw-1];
                bool bright=a-b<4;
                if(a<55 || (bright && (a<125 || (!faint && ch!=5)))) continue;
                char digit;
                double gap;
                double hash=Match(gray,p,w,font.Hash,patch,out digit,out gap,ch);
                if(hash<(faint?0.93:bright?0.90:0.82)) continue;
                int width=Math.Min(72,w-x);
                for(int row=0;row<ch;row++) Array.Copy(gray,p+row*w,strip,row*width,width);
                var hit=ReadTag(strip,width,font,patch,hash);
                if(hit==null) continue;
                // Very short readings on a four-pixel line can come from the background.
                double minimum=hit.Id.Length<4?0.98:ch==4?0.925:0.905;
                if(hit.Id.Length==4) minimum=0.94;
                if(faint) minimum=Math.Max(minimum,0.965);
                if(hit.Score>=minimum+hit.Id.Length*0.012) {
                    hit.Box.Offset(x,y);
                    yield return hit;
                }
            }
        }
    }

    // Locate the hash at progressively smaller resolutions, then refine only that line.
    static IEnumerable<Hit> Overhead(Bitmap image) {
        int w=image.Width,h=image.Height;
        var raw=Pixels(image);
        var gray=new byte[w*h];
        for(int i=0;i<gray.Length;i++) gray[i]=raw[i*4+1];
        var patch=new int[63];
        var strip=new byte[9*72];
        var hits=new List<Hit>();

        // The +/-8% refinement below overlaps adjacent levels.
        const double ratio=1.14;
        for(double scale=1/ratio;scale*10<=w && scale*5<=h;scale*=ratio) {
            int sw=(int)(w/scale),sh=(int)(h/scale);
            var view=gray;
            if(scale!=1) {
                view=new byte[sw*sh];
                Sample(gray,w,h,0,0,scale,view,sw,sh);
            }
            foreach(var font in Tags) {
                int cw=font.Width,ch=font.Height;
                for(int y=0;y<=sh-ch;y++) for(int x=0;x<=sw-2*cw;x++) {
                    int p=y*sw+x;
                    int a=view[p+(ch-2)*sw+1], b=view[p+(ch-2)*sw+cw-1];
                    if(a<48 || a-b<5) continue;
                    char digit;
                    double gap;
                    double hash=Match(view,p,sw,font.Hash,patch,out digit,out gap,ch);
                    if(hash<0.72) continue;
                    int ox=(int)(x*scale),oy=(int)(y*scale);
                    int rgb=4*(oy*w+ox);
                    if(Math.Abs(raw[rgb+2]-raw[rgb])>65) continue;
                    if(hash<0.84 && Match(view,p+cw,sw,font.Digits,patch,out digit,out gap,ch)<0.68) continue;
                    Hit best=null;
                    for(int step=-4;step<=4;step++) {
                        double zoom=scale*(1+0.02*step);
                        for(int dy=-1;dy<=1;dy++) for(int dx=-1;dx<=1;dx++) {
                            double left=(x+dx*0.4)*scale,top=(y+dy*0.4)*scale;
                            int width=Math.Min(72,(int)((w-left)/zoom));
                            if(left<0 || top<0 || width<2*cw || top+ch*zoom>h) continue;
                            Sample(gray,w,h,left,top,zoom,strip,cw,ch);
                            double match=Match(strip,0,cw,font.Hash,patch,out digit,out gap,ch);
                            if(match<0.79) continue;
                            Sample(gray,w,h,left,top,zoom,strip,width,ch);
                            var hit=ReadTag(strip,width,font,patch,match);
                            if(hit==null) continue;
                            // A complete eight-digit reading invalidates shorter prefixes at this hash.
                            if(best!=null && hit.Id.Length<8 && (best.Id.Length==8 || hit.Score<=best.Score)) continue;
                            hit.Box=Rectangle.FromLTRB((int)left,(int)top,(int)Math.Ceiling(left+hit.Box.Width*zoom),(int)Math.Ceiling(top+ch*zoom));
                            best=hit;
                        }
                    }
                    if(best!=null) hits.Add(best);
                }
            }
        }
        foreach(var candidate in CompactTags(gray,w,h,patch)) {
            // A second hash over the final digit makes a short reading unreliable.
            if(hits.Any(t=>Math.Abs(t.Box.Top-candidate.Box.Top)<4 &&
                t.Box.Left>candidate.Box.Left+5 && t.Box.Left<candidate.Box.Right)) continue;
            hits.Add(candidate);
        }
        // Several scales can read the same label. Keep one vote and require confirmation.
        var kept=new List<Hit>();
        foreach(var hit in hits.OrderByDescending(t=>t.Id.Length==8).ThenByDescending(t=>t.Score)) {
            // Competing hash positions inside the same tiny line usually indicate letter strokes.
            if(hit.Box.Height<=6 && hits.Any(t=>Math.Abs(t.Box.Top-hit.Box.Top)<2 &&
                Math.Abs(t.Box.Left-hit.Box.Left)>4 &&
                Rectangle.Intersect(t.Box,hit.Box).Width>Math.Min(t.Box.Width,hit.Box.Width)/2)) continue;
            if(kept.Any(t=>Math.Abs(t.Box.Left-hit.Box.Left)<Math.Max(5,t.Box.Height/3) && Math.Abs(t.Box.Top-hit.Box.Top)<5)) continue;
            hit.Score=0.84;
            kept.Add(hit);
            if(hit.Id.Length<8) yield return hit;
        }
    }

    static void Sample(byte[] src,int w,int h,double left,double top,double scale,byte[] dst,int width,int height) {
        for(int y=0;y<height;y++) {
            double sy=Math.Max(0,top+(y+0.5)*scale-0.5);
            int row=(int)sy*w,next=Math.Min(row+w,(h-1)*w);
            double fy=sy-(int)sy;
            for(int x=0;x<width;x++) {
                double sx=Math.Max(0,left+(x+0.5)*scale-0.5);
                int i=(int)sx,j=Math.Min(i+1,w-1);
                double fx=sx-i;
                dst[y*width+x]=(byte)((1-fy)*((1-fx)*src[row+i]+fx*src[row+j])+fy*((1-fx)*src[next+i]+fx*src[next+j]));
            }
        }
    }

    static Hit ReadTag(byte[] gray,int w,TagFont font,int[] patch,double hash) {
        int cw=font.Width,ch=font.Height,pos=cw,end=pos;
        string id="";
        double total=0;
        for(int n=0;n<8;n++) {
            double best=0;
            char next=' ';
            int start=pos;
            // Rounding a reduced glyph can leave an extra pixel between digits.
            int last=pos+(cw==4?2:1);
            // Do not match the same thin stroke twice after a narrow 1.
            int first=cw==4 && pos<end?pos:pos-1;
            for(int j=first;j<=last && j+cw<=w;j++) {
                char digit;
                double gap;
                double score=Match(gray,j,w,font.Digits,patch,out digit,out gap,ch);
                if(score>best) { best=score; next=digit; start=j; }
                // A later peak may belong to the next digit when the spacing is only two pixels.
                if(font==LowContrast && best>=0.98) break;
            }
            // The edge of a nameplate can resemble a final digit after downsampling.
            if(best>0 && best<0.86 && next!='1') {
                int variation=0;
                for(int row=1;row<ch;row++) for(int k=0;k<cw;k++) {
                    int i=row*w+start+k;
                    variation+=Math.Abs(gray[i]-gray[i-w]);
                }
                if(variation<12*cw*(ch-1)) break;
            }
            if(font==LowContrast && best<0.93) break;
            if(cw==4 && best<0.83 && id.Length>0) break;
            if(best<0.76) {
                if(best>0.72) return null;
                break;
            }
            total+=best;
            id+=next;
            end=start+cw;
            pos=end-(next=='1'?2:0);
        }
        if(id.Length==0 || end>=w-1) return null;
        if(id.Length<4 && hash<0.92) return null;
        if(total/id.Length<(id.Length<4?0.96:0.87)) return null;
        double quality=(total+hash)/(id.Length+1);
        if(quality<0.88) return null;
        return new Hit(id,new Rectangle(0,0,end,ch),quality+0.012*id.Length);
    }

    static double Match(byte[] gray,int start,int stride,Glyph[] set,int[] patch,out char digit,out double margin,int height=9) {
        int sum=0,sq=0,n=0,width=set[0].Weights.Length/height;
        digit=' ';
        margin=0;
        for(int y=0;y<height;y++,start+=stride)
            for(int x=0;x<width;x++) {
                int v=gray[start+x];
                patch[n++]=v; sum+=v; sq+=v*v;
            }
        double norm=Math.Sqrt(sq-sum*sum/(double)n);
        int minContrast=height==9?18:12;
        if(height==4 && (set==LowContrast.Hash || set==LowContrast.Digits)) minContrast=7;
        if(norm<minContrast*Math.Sqrt(n)) return 0;
        double best=0,second=0;
        foreach(var g in set) {
            double dot=0;
            for(int i=0;i<n;i++) dot+=patch[i]*g.Weights[i];
            if(dot>best) {
                if(g.Digit!=digit) second=best;
                best=dot; digit=g.Digit;
            } else if(g.Digit!=digit && dot>second) second=dot;
        }
        margin=(best-second)/norm;
        return best/norm;
    }

    struct Reading {
        public string Id;
        public double Total,Pos,Margin,Weakest;
    }

    // Keep alternative alignments: a narrow 1 can look like the edge of a wider digit.
    static Hit ReadNumber(byte[] gray,int w,int[] patch,double hash,bool fine) {
        int stop=Math.Min(42,w-4);
        var digits=new char[stop];
        var scores=new double[stop];
        var margins=new double[stop];
        var ones=new double[stop];
        var paths=new List<Reading>{new Reading{Id="",Pos=5.75,Margin=1,Weakest=1}};
        var winner=paths[0];
        int computed=4;
        for(int length=1;length<=8 && paths.Count>0;length++) {
            var next=new List<Reading>();
            foreach(var path in paths) {
                int center=(int)Math.Round(path.Pos);
                for(int j=center-1;j<=center+1 && j<stop;j++) {
                    while(computed<j) {
                        int k=++computed, start=k;
                        char unused;
                        double gap;
                        scores[k]=Match(gray,start,w,fine?FineDigits:Digits,patch,out digits[k],out margins[k]);
                        ones[k]=Match(gray,start,w,fine?FineOnes:Ones,patch,out unused,out gap);
                    }
                    for(int t=0;t<2;t++) {
                        bool narrow=t==1;
                        double score=narrow?ones[j]:scores[j];
                        double offset=j-path.Pos+(narrow?0.15:0);
                        double gain=score-0.735-0.055*offset*offset-(narrow?0.079:0);
                        if(score<0.59) continue;
                        var r=new Reading{
                            Id=path.Id+(narrow?'1':digits[j]),
                            Total=path.Total+gain,
                            Pos=path.Pos+offset*0.38+(narrow?2.9:fine?4.35:4.65),
                            Margin=narrow?path.Margin:Math.Min(path.Margin,margins[j]),
                            Weakest=Math.Min(path.Weakest,score)
                        };
                        next.Add(r);
                        if(r.Total>winner.Total) winner=r;
                    }
                }
            }
            paths=next.OrderByDescending(r=>r.Total).Take(5).ToList();
        }
        int count=winner.Id.Length, end=(int)Math.Round(winner.Pos);
        if(count==0 || count>7 || end>=w-2) return null;
        double quality=winner.Total/count+0.735;
        if(quality<0.826 || winner.Weakest<0.72 || winner.Margin<0.018) return null;
        // Don't accept a prefix when the next character remains visible.
        int strokes=0;
        for(int row=0;row<9;row++) {
            int p=row*w+end;
            if(gray[p]>145 || gray[p+1]>145) strokes++;
        }
        if(strokes>=4) {
            // A new hash starts a separate tag, even in a crowd.
            char ch;
            double gap;
            if(end+5>w || Match(gray,end,w,Hash,patch,out ch,out gap)<0.80) return null;
        }
        quality+=0.18*(hash-0.90)+0.2*(Math.Min(winner.Margin,0.12)-0.07);
        if(quality<0.835 || (count<5 && quality<0.91)) return null;
        if(count<5 || winner.Margin<0.065 || winner.Weakest<0.85 || hash<0.86 || strokes>=4)
            quality=Math.Min(0.889,quality);
        return new Hit(winner.Id,new Rectangle(0,0,end,9),Math.Min(1,quality));
    }

    static IEnumerable<Hit> Candidates(Bitmap img) {
        var raw=Pixels(img);
        int w=img.Width,h=img.Height;
        var gray=new byte[w*h];
        for(int i=0;i<gray.Length;i++) gray[i]=raw[i*4+1];
        var patch=new int[45];
        for(int y=0;y<=h-9;y++) for(int x=0;x<w-10;x++) {
            int p=y*w+x;
            int contrast=gray[p+6*w+2]-gray[p+8*w+2];
            if(gray[p+6*w+2]<95 || contrast<10) continue;
            // A bright reflection lifts the bottom of the hash as well as its strokes.
            if(contrast<32 && gray[p+8*w+2]<120) continue;
            char ch;
            double gap;
            double fineHash=Match(gray,p,w,FineHash,patch,out ch,out gap);
            bool fine=fineHash>=0.95;
            if(!fine && contrast<32) continue;
            double hash=fine?fineHash:Match(gray,p,w,Hash,patch,out ch,out gap);
            if(hash<0.80) continue;
            // Fractional vertical positions are common when names move with the camera.
            int width=Math.Min(48,w-x);
            var strip=new byte[9*width];
            for(int dy=-1;dy<=1;dy++) {
                if(y+dy<0 || y+dy+9>h) continue;
                for(int row=0;row<9;row++) for(int col=0;col<width;col++) {
                    int k=p+row*w+col;
                    strip[row*width+col]=(byte)((2*gray[k]+gray[k+dy*w])/3);
                }
                var hit=ReadNumber(strip,width,patch,hash,fine);
                if(hit==null) continue;
                // Overlapping white and green tags can leave a convincing prefix.
                int tint=0;
                for(int row=0;row<9;row++) {
                    int first=4*(p+row*w+2),last=4*(p+row*w+hit.Box.Width+1);
                    tint+=raw[last+1]-raw[last+2]-raw[first+1]+raw[first+2];
                }
                if(tint>9*30) continue;
                hit.Box.Offset(x,y);
                yield return hit;
            }
        }
    }


    // Group slightly shifted readings of the same hash before combining them with OCR.
    public static IEnumerable<Hit> Templates(Bitmap img) {
        var pending=Candidates(img).OrderByDescending(a=>a.Score).ToList();
        while(pending.Count>0) {
            var box=pending[0].Box;
            var group=pending.Where(a=>Math.Abs(a.Box.X-box.X)<5 && Math.Abs(a.Box.Y-box.Y)<5).ToList();
            foreach(var item in group) pending.Remove(item);
            var choices=group.GroupBy(a=>a.Id).Select(g=>new {
                Best=g.First(), Count=g.Count(),
                Rank=g.First().Score+Math.Min(3,g.Count()-1)*0.012+g.Key.Length*0.006
            }).OrderByDescending(a=>a.Rank).ToArray();
            var winner=choices[0];
            var best=winner.Best;
            if(winner.Count<2 && best.Score<0.90) continue;
            if(best.Score<0.86) continue;
            if(choices.Any(c=>c.Best.Id.Length>best.Id.Length && c.Best.Id.StartsWith(best.Id))) {
                // A neighbouring label can contribute a single spurious trailing stroke.
                if(winner.Count<4 || choices.Skip(1).Any(c=>c.Count>1) || best.Score<0.88) continue;
                best.Score=0.84;
            }
            if(choices.Length>1) {
                // A missing upper stroke makes 6 and 8 nearly indistinguishable.
                if(best.Score<0.90 && choices.Any(c=>c.Best.Id!=best.Id &&
                    (c.Count>1 || winner.Count<2 || best.Score<=c.Best.Score) &&
                    c.Best.Id.Replace('6','8')==best.Id.Replace('6','8'))) continue;
                if(winner.Rank-choices[1].Rank<0.025 && best.Score<0.90 && winner.Count<4) continue;
                if(winner.Rank-choices[1].Rank<0.06) best.Score=Math.Min(best.Score,0.84);
            }
            yield return best;
        }
    }

    static IEnumerable<Hit> ReadText(Bitmap crop, int zoom, OcrEngine engine, CancellationToken token) {
        int w=crop.Width*zoom,h=crop.Height*zoom;
        using(var scaled=new Bitmap(w,h))
        using(var writer=new Windows.Storage.Streams.DataWriter()) {
            using(var g=Graphics.FromImage(scaled)) {
                g.InterpolationMode=System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                g.DrawImage(crop,0,0,w,h);
            }
            writer.WriteBytes(Pixels(scaled));
            using(var image=SoftwareBitmap.CreateCopyFromBuffer(writer.DetachBuffer(),BitmapPixelFormat.Bgra8,w,h)) {
                var job=engine.RecognizeAsync(image);
                while(job.Status==Windows.Foundation.AsyncStatus.Started) {
                    if(token.IsCancellationRequested) { job.Cancel(); yield break; }
                    Thread.Sleep(10);
                }
                foreach(var line in job.GetResults().Lines) {
                    var words=line.Words.ToArray();
                    for(int i=0;i<words.Length;i++) {
                        string text=words[i].Text;
                        var r=words[i].BoundingRect;
                        double left=r.X, right=r.Right;
                        if(text=="#" && i+1<words.Length && words[i+1].BoundingRect.X-right<r.Height*0.5) {
                            text+=words[++i].Text;
                            right=words[i].BoundingRect.Right;
                        }
                        var m=Regex.Match(text,@"#([0-9]{1,7})[.,;:)\]]*$");
                        if(!m.Success || (i+1<words.Length && words[i+1].BoundingRect.X-right<r.Height*0.3
                            && Regex.IsMatch(words[i+1].Text,@"^[0-9]"))) continue;
                        left+=(right-left)*m.Index/text.Length;
                        var box=Rectangle.FromLTRB((int)(left/zoom),(int)(r.Y/zoom),
                            (int)Math.Ceiling(right/zoom),(int)Math.Ceiling(r.Bottom/zoom));
                        if(box.Right<crop.Width-1 && box.Left>0 && box.Top>0 && box.Bottom<crop.Height)
                            yield return new Hit(m.Groups[1].Value,box,box.Height>=11?1.0:0.84);
                    }
                }
            }
        }
    }

    // Other OCR passes can still read the narrow gold WH font. Keep wider chat text.
    static bool IsGoldWH(Bitmap image,Hit hit) {
        var box=hit.Box;
        if(box.Width>0.62*box.Height*(hit.Id.Length+1)) return false;
        int gold=0;
        for(int y=box.Top;y<box.Bottom;y++)
            for(int x=box.Left;x<box.Right;x++) {
                var c=image.GetPixel(x,y);
                int span=c.R-c.B;
                if(span>45 && c.R>c.G && c.G-c.B>span*0.55) gold++;
            }
        return gold>box.Width*box.Height/10;
    }

    enum Ink { Red, Green, White, Dim, Gray }

    static IEnumerable<Hit> ReadLabels(Bitmap part,OcrEngine engine,CancellationToken token) {
        bool small=part.Width<=256 && part.Height<=160;
        var pixels=Pixels(part);
        var buffer=new byte[pixels.Length];
        var found=new List<Hit>();
        using(var mask=new Bitmap(part.Width,part.Height)) {
            foreach(var ink in new[]{Ink.Red,Ink.Green,Ink.White,Ink.Dim,Ink.Gray}) {
                token.ThrowIfCancellationRequested();
                if(ink==Ink.Dim && small) continue;
                if(ink==Ink.Gray && (!small || found.Count>0)) continue;
                int count=0;
                for(int i=0;i<pixels.Length;i+=4) {
                    int b=pixels[i], g=pixels[i+1], r=pixels[i+2];
                    bool on=ink==Ink.Red ? r-Math.Max(g,b)>40 :
                        ink==Ink.Green ? g-Math.Max(r,b)>25 :
                        ink==Ink.Dim ? g>100 && Math.Abs(r-b)<35 : g>120;
                    if(on) count++;
                    buffer[i]=buffer[i+1]=buffer[i+2]=ink==Ink.Gray?(byte)g:on?(byte)255:(byte)0;
                    buffer[i+3]=255;
                }
                if(count<25 && ink!=Ink.Gray) continue;
                var bits=mask.LockBits(new Rectangle(Point.Empty,mask.Size),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb);
                try { Marshal.Copy(buffer,0,bits.Scan0,buffer.Length); }
                finally { mask.UnlockBits(bits); }
                int zoom=small ? (ink==Ink.White?5:7) : 3;
                found.AddRange(ReadText(mask,zoom,engine,token).Where(h=>ink!=Ink.Dim || h.Box.Height>=11));
            }
        }
        var normal=ReadText(part,2,engine,token);
        return small ? found.Concat(normal.Where(h=>!found.Any(f=>f.Box.IntersectsWith(h.Box)))) : normal.Concat(found);
    }

    const int StepX=420, StepY=260, PadX=80, PadY=30;

    // Anchor OCR tiles to the frozen screen so dragging an edge cannot rescale the text.
    public static Rectangle Context(Rectangle area,Size screen) {
        var bounds=Rectangle.FromLTRB(area.Left/StepX*StepX-PadX,area.Top/StepY*StepY-PadY,
            ((area.Right-1)/StepX+1)*StepX+PadX,((area.Bottom-1)/StepY+1)*StepY+PadY);
        return Rectangle.Intersect(bounds,new Rectangle(Point.Empty,screen));
    }

    public static List<Hit> Find(Bitmap crop,CancellationToken token,int originX=0,int originY=0,Rectangle? selection=null) {
        var area=selection ?? new Rectangle(originX,originY,crop.Width,crop.Height);
        var all=new List<Hit>();
        var engine=OcrEngine.TryCreateFromLanguage(new Windows.Globalization.Language("en-US"))
            ?? OcrEngine.TryCreateFromUserProfileLanguages();
        // Each tile owns the centres in its core. The padding gives OCR the rest of the label.
        for(int y=originY==0?0:PadY;y+originY<area.Bottom;y+=StepY) {
            for(int x=originX==0?0:PadX;x+originX<area.Right;x+=StepX) {
                token.ThrowIfCancellationRequested();
                var core=new Rectangle(x,y,StepX,StepY);
                var rect=Rectangle.Intersect(Rectangle.Inflate(core,PadX,PadY),new Rectangle(Point.Empty,crop.Size));
                using(var part=crop.Clone(rect,PixelFormat.Format32bppArgb)) {
                    var tags=Overhead(part).ToList();
                    IEnumerable<Hit> hits=Templates(part).Concat(tags);
                    // Several masks can repeat the same OCR error on a four-pixel line.
                    if(engine!=null) hits=hits.Concat(ReadLabels(part,engine,token).Where(o=>
                        !tags.Any(t=>t.Box.Height<=7 && Math.Abs(t.Box.Left-o.Box.Left)<5 &&
                            Math.Abs(t.Box.Top-o.Box.Top)<5 && o.Box.Height<=9)));
                    foreach(var hit in hits) {
                        if(IsGoldWH(part,hit)) continue;
                        hit.Box.Offset(rect.Location);
                        int cx=hit.Box.X+hit.Box.Width/2, cy=hit.Box.Y+hit.Box.Height/2;
                        if(!core.Contains(cx,cy) || !area.Contains(cx+originX,cy+originY)) continue;
                        hit.Box.Offset(originX,originY);
                        all.Add(hit);
                    }
                }
            }
        }
        // Vote only within the same label. Separate occurrences belong to the UI's duplicate setting.
        var result=new List<Hit>();
        var pending=all.OrderByDescending(h=>h.Score).ThenByDescending(h=>h.Id.Length).ToList();
        while(pending.Count>0) {
            var first=pending[0];
            var group=pending.Where(h=>Math.Abs(h.Box.X-first.Box.X)<5 &&
                Math.Abs(h.Box.Y-first.Box.Y)<(h.Id==first.Id?Math.Max(12,first.Box.Height):5)).ToList();
            foreach(var hit in group) pending.Remove(hit);
            // One extra vote for a shorter reading can come from two masks losing the same digit.
            int shortest=group.Min(h=>h.Id.Length);
            var choices=group.GroupBy(h=>h.Id).OrderByDescending(g=>g.Count()+(g.Key.Length>shortest?1:0))
                .ThenByDescending(g=>g.Key.Length).ToList();
            var winner=choices[0].First();
            if(choices.Count>1 && choices[0].Count()<=choices[1].Count())
                winner.Score=Math.Min(winner.Score,0.84);
            result.Add(winner);
        }
        return result.OrderBy(a=>a.Box.Y).ThenBy(a=>a.Box.X).ToList();
    }
}
public class ScannerWindow : Form {
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr value);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr GetProp(IntPtr hwnd,string name);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr hwnd,int message,IntPtr value,IntPtr pid);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern bool SetProp(IntPtr hwnd,string name,IntPtr value);
    static readonly IntPtr workerId=new IntPtr(System.Diagnostics.Process.GetCurrentProcess().Id);
    static readonly IntPtr binder=new IntPtr(long.Parse(Environment.GetEnvironmentVariable("MJScannerWindow")));
    [Flags] enum Options { CloseOnCopy=1, Hash=2, Unique=4, Magnifier=8, List=16 }
    readonly Options options=(Options)GetProp(binder,"MJScannerFlags").ToInt32();
    bool EnabledOption(Options option) { return (options & option)!=0; }
    readonly Bitmap frame;
    readonly List<ButtonArea> buttons=new List<ButtonArea>();
    readonly HashSet<string> selected=new HashSet<string>();
    static Color Theme(string key) {
        return Color.FromArgb(unchecked((int)GetProp(binder,"MJScanner_"+key).ToInt64()));
    }
    readonly Color side=Theme("side"),card=Theme("card"),line=Theme("line2"),ink=Theme("hi"),
        muted=Theme("dimL"),accent=Theme("acc"),hover=Theme("hoverFill"),chosen=Theme("sel"),
        onAccent=Theme("onacc"),accentHot=Theme("accH"),accentText=Theme("accL");
    readonly Font title,small,number;
    List<Hit> hits=new List<Hit>();
    Point mouse,origin;
    Rectangle area;
    bool dragging,busy;
    int zoom=4,scroll;
    string note="";
    Hit pending;
    CancellationTokenSource request;
    class ButtonArea {
        public Rectangle Bounds;
        public Action Click;
        public Hit Item;
    }
    public static void Run(int pid,string signal) {
        try { SetThreadDpiAwarenessContext(new IntPtr(-4)); } catch(EntryPointNotFoundException) {}
        using(var parent=System.Diagnostics.Process.GetProcessById(pid))
        using(var done=EventWaitHandle.OpenExisting(signal+"-done"))
        using(var start=EventWaitHandle.OpenExisting(signal)) {
            while(!parent.HasExited) {
                if(!start.WaitOne(500)) continue;
                if(parent.HasExited) break;
                var target=GetProp(binder,"MJScannerTarget");
                var source=GetForegroundWindow();
                var screen=Screen.FromHandle(source).Bounds;
                using(var image=new Bitmap(screen.Width,screen.Height)) {
                    using(var g=Graphics.FromImage(image)) {
                        if(target==IntPtr.Zero || (target!=binder && GetForegroundWindow()!=target)) {
                            done.Set();
                            continue;
                        }
                        g.CopyFromScreen(screen.Location,Point.Empty,image.Size);
                    }
                    using(var window=new ScannerWindow(image))
                    using(var timer=new System.Windows.Forms.Timer()) {
                        window.Bounds=screen;
                        bool ready=false, retried=false;
                        timer.Interval=300;
                        timer.Tick+=delegate {
                            if(parent.HasExited || GetProp(binder,"MJScannerTarget")==IntPtr.Zero) {
                                window.Close();
                                return;
                            }
                            var active=GetForegroundWindow();
                            if(active==window.Handle) {
                                ready=true;
                                return;
                            }
                            // The game can briefly reclaim focus while the overlay appears.
                            if(!ready && !retried && active==source) {
                                retried=true;
                                window.Activate();
                                return;
                            }
                            if(!ready) PostMessage(binder,0x8052,IntPtr.Zero,workerId);
                            window.Close();
                        };
                        window.Shown+=delegate {
                            SetProp(binder,"MJScannerReady",window.Handle);
                            timer.Start();
                        };
                        window.Deactivate+=delegate { if(ready) window.Close(); };
                        if(GetProp(binder,"MJScannerTarget")==target) window.ShowDialog();
                        done.Set();
                    }
                }
            }
        }
    }

    public ScannerWindow(Bitmap image) {
        frame=image;
        DoubleBuffered=true;
        AutoScaleMode=AutoScaleMode.None;
        FormBorderStyle=FormBorderStyle.None;
        StartPosition=FormStartPosition.Manual;
        TopMost=true;
        ShowInTaskbar=false;
        KeyPreview=true;
        string family=Environment.GetEnvironmentVariable("MJScannerFont");
        Font=new Font(family,14,FontStyle.Regular,GraphicsUnit.Pixel);
        number=new Font(family,14,FontStyle.Bold,GraphicsUnit.Pixel);
        title=new Font(family,17,FontStyle.Bold,GraphicsUnit.Pixel);
        small=new Font(family,13,FontStyle.Regular,GraphicsUnit.Pixel);
        Disposed+=delegate { title.Dispose(); small.Dispose(); number.Dispose(); Font.Dispose(); };
        Cursor=Cursors.Cross;
        Shown+=delegate { Activate(); mouse=PointToClient(Cursor.Position); };
        FormClosed+=delegate { if(request!=null) request.Cancel(); };
    }
    protected override void OnKeyDown(KeyEventArgs e) {
        if(e.KeyCode==Keys.Escape) Close();
        if(e.Control && e.KeyCode==Keys.C) CopyGroup();
    }
    protected override void OnMouseWheel(MouseEventArgs e) {
        if(!dragging && !area.IsEmpty && PanelRect().Contains(e.Location))
            scroll=Math.Max(0,Math.Min(Math.Max(0,Rows().Count-Capacity()),scroll-Math.Sign(e.Delta)));
        else zoom=Math.Max(2,Math.Min(8,zoom+Math.Sign(e.Delta)));
        Invalidate();
    }
    protected override void OnMouseMove(MouseEventArgs e) {
        mouse=e.Location;
        Cursor=!dragging && buttons.Any(b=>b.Bounds.Contains(mouse))?Cursors.Hand:Cursors.Cross;
        if(dragging) area=Rectangle.Intersect(ClientRectangle,Rectangle.FromLTRB(
            Math.Min(mouse.X,origin.X),Math.Min(mouse.Y,origin.Y),
            Math.Max(mouse.X,origin.X),Math.Max(mouse.Y,origin.Y)));
        Invalidate();
    }
    protected override void OnMouseDown(MouseEventArgs e) {
        if(e.Button!=MouseButtons.Left) return;
        var btn=buttons.LastOrDefault(b=>b.Bounds.Contains(e.Location));
        if(btn!=null) { btn.Click(); Invalidate(); return; }
        if(request!=null) request.Cancel();
        Capture=true;
        origin=mouse=e.Location;
        dragging=true;
        area=Rectangle.Empty;
        ResetResults();
    }
    void ResetResults() {
        busy=false; scroll=0; pending=null; note="";
        hits.Clear(); selected.Clear(); buttons.Clear();
        Invalidate();
    }
    protected override async void OnMouseUp(MouseEventArgs e) {
        if(!dragging || e.Button!=MouseButtons.Left) return;
        OnMouseMove(e);
        dragging=false; Capture=false;
        if(area.Width<10 || area.Height<9) { area=Rectangle.Empty; Invalidate(); return; }
        busy=true;
        var rect=area;
        request=new CancellationTokenSource();
        var token=request.Token;
        Invalidate();
        try {
            var context=Scan.Context(rect,frame.Size);
            using(var part=frame.Clone(context,PixelFormat.Format32bppArgb)) {
                var found=await Task.Run(()=>Scan.Find(part,token,context.X,context.Y,rect));
                if(token.IsCancellationRequested || IsDisposed) return;
                hits=found;
                if(hits.Count==0) note="Ничего не найдено. Выделите заново";
            }
        } catch(OperationCanceledException) {}
        catch(Exception) { if(!token.IsCancellationRequested) note="Ошибка OCR. Проверьте языки Windows"; }
        finally { if(!token.IsCancellationRequested && !IsDisposed) { busy=false; Invalidate(); } }
    }
    List<Hit> Rows() {
        return EnabledOption(Options.Unique)
            ?hits.GroupBy(h=>h.Id).Select(g=>g.OrderByDescending(h=>h.Score).First()).ToList():hits;
    }
    void Copy(IEnumerable<string> ids) {
        var list=ids.ToArray();
        if(list.Length==0) { note="Сначала проверьте статики с ?"; return; }
        string prefix=EnabledOption(Options.Hash)?"#":"";
        try { Clipboard.SetText(String.Join(" ",list.Select(id=>prefix+id))); }
        catch(ExternalException) { note="Буфер занят. Повторите"; return; }
        foreach(string id in list.Distinct().Take(20).Reverse())
            PostMessage(binder,0x8051,new IntPtr(int.Parse("1"+id)),workerId);
        if(EnabledOption(Options.CloseOnCopy)) { Close(); return; }
        note=list.Length==1?"Скопировано  "+list[0]:"Скопировано статиков: "+list.Length;
        selected.Clear(); pending=null;
        Invalidate();
    }
    void CopyGroup() {
        if(busy || hits.Count==0) return;
        Copy(Rows().Where(h=>h.Score>=0.9 && (selected.Count==0 || selected.Contains(h.Id))).Select(h=>h.Id));
    }
    void Pick(Hit h) {
        if(h.Score<0.9) {
            if(pending!=h) { pending=h; note="Сверьте статик. Ещё клик для выбора"; return; }
            h.Score=1;
        }
        pending=null;
        if((ModifierKeys&Keys.Control)!=0) {
            if(!selected.Add(h.Id)) selected.Remove(h.Id);
            note="Выбрано: "+selected.Count;
        } else Copy(new[]{h.Id});
    }

    const int RowHeight=40;
    int Capacity() { return Math.Min(12,Math.Max(1,(Height-174)/RowHeight)); }
    Rectangle PanelRect() {
        if(!EnabledOption(Options.List) || area.IsEmpty) return Rectangle.Empty;
        int n=Math.Min(Capacity(),Rows().Count);
        int x=area.Left+area.Width/2<Width/2?Width-296:16;
        return new Rectangle(x,16,280, n==0?92:138+n*RowHeight);
    }
    static GraphicsPath Rounded(Rectangle r,int radius) {
        var path=new GraphicsPath();
        int d=radius*2;
        path.AddArc(r.X,r.Y,d,d,180,90);
        path.AddArc(r.Right-d,r.Y,d,d,270,90);
        path.AddArc(r.Right-d,r.Bottom-d,d,d,0,90);
        path.AddArc(r.X,r.Bottom-d,d,d,90,90);
        path.CloseFigure();
        return path;
    }
    static void Box(Graphics g,Rectangle r,int radius,Color fill,Color border=default(Color)) {
        using(var path=Rounded(r,radius))
        using(var brush=new SolidBrush(fill)) {
            g.FillPath(brush,path);
            if(!border.IsEmpty) using(var pen=new Pen(border)) g.DrawPath(pen,path);
        }
    }
    static void TextAt(Graphics g,string value,Font font,Rectangle r,Color color,bool center=false) {
        TextRenderer.DrawText(g,value,font,r,color,TextFormatFlags.VerticalCenter|TextFormatFlags.NoPadding|
            TextFormatFlags.SingleLine|TextFormatFlags.EndEllipsis|(center?TextFormatFlags.HorizontalCenter:TextFormatFlags.Left));
    }
    static void CopyIcon(Graphics g,int x,int y,Color color,bool check) {
        using(var pen=new Pen(color,1.6f)) {
            pen.LineJoin=LineJoin.Round;
            if(check) g.DrawLines(pen,new[]{new Point(x,y+7),new Point(x+5,y+12),new Point(x+14,y+2)});
            else {
                using(var path=Rounded(new Rectangle(x+4,y+4,10,11),2)) g.DrawPath(pen,path);
                g.DrawLines(pen,new[]{new Point(x,y+10),new Point(x,y),new Point(x+10,y)});
            }
        }
    }
    void Result(Graphics g,Rectangle r,Hit h,bool tag) {
        buttons.Add(new ButtonArea{Bounds=r,Click=()=>Pick(h),Item=h});
        bool hot=r.Contains(mouse),picked=selected.Contains(h.Id);
        int x=r.X+(tag?9:12),mid=r.Y+r.Height/2;
        Box(g,r,tag?7:9,picked?chosen:hot?hover:card,picked||hot?accent:tag?line:Color.Empty);
        TextAt(g,"#"+h.Id,number,new Rectangle(x,r.Y,80,r.Height),ink);
        if(h.Score<0.9) {
            var badge=new Rectangle(tag?r.Right-44:x+82,mid-9,18,18);
            Box(g,badge,9,chosen);
            TextAt(g,"?",number,badge,accentText,true);
        }
        CopyIcon(g,r.Right-(tag?22:28),mid-7,hot||picked?accentText:muted,picked);
    }
    void DrawPanel(Graphics g,Rectangle panel) {
        int x=panel.X+14,y=panel.Y+12;
        Box(g,panel,14,side,line);
        var rows=Rows();
        using(var pen=new Pen(accent,2)) {
            g.DrawEllipse(pen,x+2,y+7,12,12);
            g.DrawLine(pen,x+13,y+18,x+18,y+23);
        }
        TextAt(g,"Сканер статиков",title,new Rectangle(x+29,y,160,30),ink);
        var count=new Rectangle(x+184,y+4,32,22);
        Box(g,count,7,chosen);
        TextAt(g,rows.Count.ToString(),number,count,accentText,true);
        var close=new Rectangle(x+224,y,28,28);
        buttons.Add(new ButtonArea{Bounds=close,Click=Close});
        bool hot=close.Contains(mouse);
        if(hot) Box(g,close,7,Color.FromArgb(229,72,77));
        using(var pen=new Pen(hot?Color.White:muted,1.6f)) {
            g.DrawLine(pen,close.X+9,y+9,close.X+19,y+19);
            g.DrawLine(pen,close.X+19,y+9,close.X+9,y+19);
        }
        y+=40;
        for(int i=scroll;i<Math.Min(rows.Count,scroll+Capacity());i++,y+=RowHeight)
            Result(g,new Rectangle(x,y,252,34),rows[i],false);
        if(rows.Count>Capacity()) {
            int track=Capacity()*RowHeight-6, thumb=track*Capacity()/rows.Count;
            Box(g,new Rectangle(panel.Right-8,panel.Y+52+scroll*track/rows.Count,3,Math.Max(4,thumb)),1,accent);
        }
        if(rows.Count>0) {
            var copy=new Rectangle(x,y+5,252,37);
            bool enabled=rows.Any(h=>h.Score>=0.9);
            if(enabled) buttons.Add(new ButtonArea{Bounds=copy,Click=CopyGroup});
            Box(g,copy,9,enabled?(copy.Contains(mouse)?accentHot:accent):card);
            string label=selected.Count>0?"Скопировать выбранные":rows.Any(h=>h.Score<0.9)?"Скопировать без ?":"Скопировать все";
            TextAt(g,enabled?label:"Сверьте статики с ?",number,copy,enabled?onAccent:muted,true);
            y+=49;
        }
        string msg=busy?"Распознавание…":note!=""?note:rows.Count>Capacity()?"Прокрутка списка колёсиком":"Ctrl + клик для выбора нескольких";
        TextAt(g,msg,small,new Rectangle(x,y,252,24),muted,true);
    }
    void Tip(Graphics g,string text) {
        int w=Math.Min(Width-24,TextRenderer.MeasureText(text,Font).Width+32);
        var r=new Rectangle((Width-w)/2,Height-62,w,40);
        Box(g,r,10,side,line);
        TextAt(g,text,Font,r,ink,true);
    }
    void Magnify(Graphics g,Rectangle source,Point anchor,int factor) {
        if(!EnabledOption(Options.Magnifier)) return;
        int w=source.Width*factor,h=source.Height*factor;
        int x=anchor.X+w+24<Width?anchor.X+16:Math.Max(0,anchor.X-w-16);
        int y=anchor.Y+h+24<Height?anchor.Y+16:Math.Max(0,anchor.Y-h-16);
        var panel=dragging?Rectangle.Empty:PanelRect();
        if(panel.Contains(anchor) && w+panel.Width+40<=Width) {
            x=panel.Left<Width/2?panel.Right+12:panel.Left-w-12;
            y=Math.Max(6,Math.Min(Height-h-6,anchor.Y-h/2));
        }
        var dst=new Rectangle(x,y,w,h);
        var state=g.Save();
        Box(g,Rectangle.Inflate(dst,4,4),10,side,line);
        using(var clip=Rounded(dst,7)) g.SetClip(clip);
        g.FillRectangle(Brushes.Black,dst);
        g.InterpolationMode=System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
        g.PixelOffsetMode=System.Drawing.Drawing2D.PixelOffsetMode.Half;
        g.DrawImage(frame,dst,source,GraphicsUnit.Pixel);
        g.Restore(state);
    }
    protected override void OnPaint(PaintEventArgs e) {
        var g=e.Graphics;
        buttons.Clear();
        g.SmoothingMode=SmoothingMode.AntiAlias;
        g.DrawImageUnscaled(frame,0,0);
        using(var dim=new SolidBrush(Color.FromArgb(96,0,0,0))) g.FillRectangle(dim,ClientRectangle);
        if(!area.IsEmpty) {
            g.DrawImage(frame,area,area,GraphicsUnit.Pixel);
            using(var pen=new Pen(accent,2)) g.DrawRectangle(pen,area);
        }
        if(dragging) {
            Magnify(g,new Rectangle(mouse.X-24,mouse.Y-10,48,20),mouse,zoom);
            return;
        }
        var panel=PanelRect();
        if(area.IsEmpty)
            Tip(g,"Выделите область мышью"+(EnabledOption(Options.Magnifier)?"   ·   Колесо — лупа":"")+"   ·   Esc — выход");
        else if(!panel.IsEmpty) DrawPanel(g,panel);
        else if(busy || note!="") Tip(g,busy?"Распознавание…":note);
        foreach(var hit in hits) {
            var h=hit;
            var b=h.Box;
            if(panel.IntersectsWith(b)) continue;
            int w=TextRenderer.MeasureText("#"+h.Id,number).Width+(h.Score<0.9?54:34);
            int y=b.Y+b.Height/2-14;
            foreach(var r in new[]{new Rectangle(b.Right+6,y,w,28),new Rectangle(b.Left-w-6,y,w,28),
                                  new Rectangle(b.X,b.Bottom+5,w,28),new Rectangle(b.X,b.Y-33,w,28)}) {
                if(!ClientRectangle.Contains(r) || panel.IntersectsWith(r) || buttons.Any(a=>a.Bounds.IntersectsWith(r))
                    || hits.Any(a=>a.Box.IntersectsWith(r))) continue;
                Result(g,r,h,true);
                break;
            }
        }
        var over=buttons.LastOrDefault(b=>b.Bounds.Contains(mouse));
        var active=over==null?pending:over.Item;
        if(active!=null) {
            var rect=active.Box;
            rect.Inflate(3,3);
            using(var pen=new Pen(accent,2)) g.DrawRectangle(pen,rect);
            Magnify(g,rect,mouse,Math.Min(zoom,Math.Max(1,Width/2/rect.Width)));
        } else if(over==null && area.IsEmpty)
            Magnify(g,new Rectangle(mouse.X-24,mouse.Y-10,48,20),mouse,zoom);
    }
}
// MJScannerSource
*/

class Clicker {
    static hotkey := "", timer := 0, running := false
    static ignoreFirstLeftUp := false
    static mouseInput := 0, mouseInputSize := 0


    static Apply() {
        this.Stop()
        HotIf(HotCond("clickerGame", (*) => GameActive()))
        if this.hotkey != ""
            try Hotkey(this.hotkey, "Off")
        this.hotkey := ""
        if Cfg.ClickerEnabled && Cfg.ClickerKey != "" {
            key := "$~*" LatinKey.Physical(Cfg.ClickerKey)
            try {
                Hotkey(key, (*) => Clicker.Start(), "On")
                this.hotkey := key
            } catch {
                Toast("Не удалось назначить кнопку кликера: " LatinKey.Pretty(Cfg.ClickerKey))
            }
        }
        HotIf()
        Overlay.UpdateIndicator()
    }

    static Stop() {
        if this.timer
            SetTimer(this.timer, 0)
        this.running := false
    }

    static Start() {
        if ReportClicker.on || !Cfg.ClickerEnabled || !GameActive()
            return
        key := LatinKey.Physical(LatinKey.BaseKey(Cfg.ClickerKey))
        if !GetKeyState(key, "P")
            return
        if Cfg.ClickerMode = "toggle" && this.running {
            this.Stop()
            KeyWait(key)
            return
        }
        if this.running
            return
        this.running := true
        if !this.timer
            this.timer := () => Clicker.Tick()
        this.Tick()
        if this.running
            SetTimer(this.timer, Cfg.ClickerInterval)
        if Cfg.ClickerMode = "toggle"
            KeyWait(key)
    }

    static Tick() {
        key := LatinKey.Physical(LatinKey.BaseKey(Cfg.ClickerKey))
        if !GameActive() || (Cfg.ClickerMode = "hold" && !GetKeyState(key, "P")) {
            this.Stop()
            return
        }
        this.SendClick()
    }

    static SendClick() {
        if !this.mouseInput {
            this.mouseInputSize := A_PtrSize = 8 ? 40 : 28
            flags := A_PtrSize = 8 ? 20 : 16
            this.mouseInput := Buffer(this.mouseInputSize * 2, 0)
            NumPut("UInt", 0x2, this.mouseInput, flags)
            NumPut("UInt", 0x4, this.mouseInput, this.mouseInputSize + flags)
        }
        DllCall("user32\SendInput", "UInt", 2, "Ptr", this.mouseInput.Ptr, "Int", this.mouseInputSize, "UInt")
    }

    static CaptureMouse(wParam, lParam, msg, hwnd) {
        if !UI.ih
            return
        if !WinActive("ahk_id " Settings.g.Hwnd)
            return
        if msg = 0x202 && this.ignoreFirstLeftUp {
            this.ignoreFirstLeftUp := false
            return
        }
        switch msg {
        case 0x202: key := "LButton"
        case 0x205: key := "RButton"
        case 0x208: key := "MButton"
        case 0x20C: key := ((wParam >> 16) & 0xFFFF) = 1 ? "XButton1" : "XButton2"
        default: return
        }
        UI.capKey := LatinKey.Modifiers() key
        SetTimer(() => Clicker.FinishMouseCapture(), -1)
        return 0
    }

    static FinishMouseCapture() {
        if UI.ih
            UI.ih.Stop()
    }
}

class ReportClicker {
    static on := false, busy := false, hot := "", pace := 1

    static Apply() {
        this.on := false
        HotIf(HotCond("reportGame", (*) => GameActive()))
        try {
            if this.hot != ""
                Hotkey(this.hot, "Off")
            this.hot := ""
            if Cfg.ReportKey != "" && !Settings.KeyOwner(Cfg.ReportKey, "reportKey") {
                key := "$" LatinKey.Physical(Cfg.ReportKey)
                Hotkey(key, (*) => ReportClicker.Toggle(), "On")
                this.hot := key
            }
        } catch {
            Toast("Не удалось назначить клавишу репортов")
        } finally HotIf()
    }

    static Toggle() {
        if this.busy
            this.on := false
        else if GameActive() {
            Clicker.Stop()
            this.hwnd := GameActive()
            this.busy := this.on := true
            KeyWait(LatinKey.Physical(LatinKey.BaseKey(Cfg.ReportKey)))
            SetTimer(() => ReportClicker.Run(), -1)
            return
        }
        KeyWait(LatinKey.Physical(LatinKey.BaseKey(Cfg.ReportKey)))
    }

    static Active(answering := false) {
        if !this.on
            return false
        if !WinActive("ahk_id " this.hwnd)
            return this.StopSearch("GTA5 потеряла фокус")
        WinGetPos(&x, &y, &w, &h, this.hwnd)
        this.ox := x, this.oy := y
        if w != this.width || h != this.height
            return this.StopSearch("изменился размер окна GTA5")
        ; During the reply pause no clicks are allowed. Check the list again before scanning.
        if !answering && this.Px(this.SX(1130), this.SY(1013)) = 0x181818
            return this.StopSearch("не виден список репортов")
        if !WinActive("ahk_id " this.hwnd)
            return this.StopSearch("GTA5 потеряла фокус")
        return this.on
    }

    static StopSearch(reason) {
        this.on := false
        Toast("Поиск остановлен — " reason)
        return false
    }

    static Run() {
        timer := false
        try {
            if !this.on || !WinActive("ahk_id " this.hwnd)
                return
            WinGetPos(&x, &y, &w, &h, this.hwnd)
            this.ox := x, this.oy := y
            this.width := w, this.height := h
            if Cfg.ReportRes != "auto" {
                dims := StrSplit(Cfg.ReportRes, "x")
                w := Integer(dims[1]), h := Integer(dims[2])
            }
            if w < 640 || h < 360 || w > this.width || h > this.height {
                Toast("Проверьте разрешение игры в настройках кликера")
                return
            }
            this.SetScale(w, h)
            this.ClickGap := [4, 1, 0][Cfg.ReportSpeed]
            this.Pace := [12, 1, 0][Cfg.ReportSpeed]
            this.pendingRow := -1
            this.InitPx()
            timer := DllCall("winmm\timeBeginPeriod", "UInt", 1) = 0
            ProcessSetPriority("H")
            Overlay.UpdateIndicator()
            Toast("Поиск репортов включён")
            while this.Active() {
                this.Pass()
                Sleep(this.Pace)
            }
        } catch {
            Toast("Не удалось проверить окно репортов")
        } finally {
            this.on := false
            if timer
                DllCall("winmm\timeEndPeriod", "UInt", 1)
            try ProcessSetPriority("A")
            this.FreeSnap()
            if this.hdc
                DllCall("ReleaseDC", "Ptr", 0, "Ptr", this.hdc)
            this.hdc := 0, this.fast := false, this.busy := false
            Overlay.UpdateIndicator()
        }
    }

    static CheckX := 332, CheckY0 := 220, CheckStep := 147
    static ClickX := 680, ClickY0 := 230, ClickStep := 134
    static FieldX := 1234, FieldY := 1032
    static FieldReadyX := 1500, FieldReadyY := 1032, ReadyMax := 6000
    static pendingRow := -1, pendUntil := 0, PendMax := 6000
    static Cards := 7
    static ClickGap := 1
    static Main := 0x222222
    static MainTol := 1
    static Taken := 0xB3264E
    static Green := 0x156C15
    static WaitMax := 8000
    static LooseTol := 6
    static IconPts := [[675, 549], [735, 549], [675, 621], [735, 621]]

    static Probe := [[6, 0], [0, 10], [6, 10], [0, 20]]

    static fast := false, hdc := 0, hwnd := 0, ox := 0, oy := 0
    static useSnap := false, sdc := 0, sbm := 0, sold := 0, sbits := 0, sw := 0, sh := 0

    static InitPx() {
        this.fast := false
        this.FreeSnap()
        try {
            this.hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
            if !this.hdc || !this.hwnd
                return
            ok := 0
            for p in [[this.CheckX, this.CheckY0], [this.CheckX, this.CheckY0 + this.CheckStep * 3], [this.ClickX, this.ClickY0]] {
                if this.PxFast(p[1], p[2]) = Integer(PixelGetColor(p[1], p[2]))
                    ok++
            }
            this.fast := ok >= 2
            if this.fast
                this.InitSnap()
        }
    }

    static InitSnap() {
        mx := 0, my := 0
        for p in this.Probe {
            mx := Max(mx, p[1])
            my := Max(my, p[2])
        }
        w := mx + 1
        h := this.CheckStep * (this.Cards - 1) + my + 1
        sdc := DllCall("CreateCompatibleDC", "Ptr", this.hdc, "Ptr")
        if !sdc
            return
        bi := Buffer(40, 0)
        NumPut("UInt", 40, bi, 0)
        NumPut("Int", w, bi, 4)
        NumPut("Int", -h, bi, 8)
        NumPut("UShort", 1, bi, 12)
        NumPut("UShort", 32, bi, 14)
        bits := 0
        hbm := DllCall("CreateDIBSection", "Ptr", sdc, "Ptr", bi, "UInt", 0, "Ptr*", &bits, "Ptr", 0, "UInt", 0, "Ptr")
        if !hbm || !bits {
            DllCall("DeleteDC", "Ptr", sdc)
            return
        }
        this.sold := DllCall("SelectObject", "Ptr", sdc, "Ptr", hbm, "Ptr")
        this.sdc := sdc, this.sbm := hbm, this.sbits := bits, this.sw := w, this.sh := h
        try {
            this.Snap()
            ok := 0
            for k in [0, 3] {
                if this.SnapPx(0, this.CheckStep * k) = Integer(PixelGetColor(this.CheckX, this.CheckY0 + this.CheckStep * k))
                    ok++
            }
            if ok < 2 {
                this.FreeSnap()
                return
            }
            t0 := 0, t1 := 0, t2 := 0
            DllCall("QueryPerformanceCounter", "Int64*", &t0)
            loop 15
                this.Snap()
            DllCall("QueryPerformanceCounter", "Int64*", &t1)
            loop 15 {
                loop this.Cards
                    this.PxFast(this.CheckX, this.CheckY0 + this.CheckStep * (A_Index - 1))
            }
            DllCall("QueryPerformanceCounter", "Int64*", &t2)
            if t1 - t0 <= t2 - t1
                this.useSnap := true
            else
                this.FreeSnap()
        } catch
            this.FreeSnap()
    }

    static FreeSnap() {
        this.useSnap := false
        this.sbits := 0
        if this.sdc {
            if this.sold
                DllCall("SelectObject", "Ptr", this.sdc, "Ptr", this.sold)
            if this.sbm
                DllCall("DeleteObject", "Ptr", this.sbm)
            DllCall("DeleteDC", "Ptr", this.sdc)
        }
        this.sdc := 0, this.sbm := 0, this.sold := 0
    }

    static Snap() {
        if !this.sdc
            throw Error("snap")
        if !DllCall("gdi32\BitBlt", "Ptr", this.sdc, "Int", 0, "Int", 0, "Int", this.sw, "Int", this.sh, "Ptr", this.hdc, "Int", this.CheckX + this.ox, "Int", this.CheckY0 + this.oy, "UInt", 0x00CC0020, "Int")
            throw Error("snap")
    }

    static SnapPx(dx, dy) {
        if !this.sbits
            throw Error("px")
        return NumGet(this.sbits, (dy * this.sw + dx) * 4, "UInt") & 0xFFFFFF
    }

    static Col(k, dx, dy) {
        if this.useSnap
            return this.SnapPx(dx, this.CheckStep * k + dy)
        return this.Px(this.CheckX + dx, this.CheckY0 + this.CheckStep * k + dy)
    }

    static PxFast(x, y) {
        v := DllCall("gdi32\GetPixel", "Ptr", this.hdc, "Int", x + this.ox, "Int", y + this.oy, "UInt")
        if v = 0xFFFFFFFF
            throw Error("px")
        return ((v & 0xFF) << 16) | (v & 0xFF00) | ((v >> 16) & 0xFF)
    }

    static Px(x, y) {
        return this.fast ? this.PxFast(x, y) : Integer(PixelGetColor(x, y))
    }
    static baseSet := 0, resW := 1920, resH := 1080

    static SetScale(w, h) {
        if !this.baseSet
            this.baseSet := {cx: this.CheckX, cy: this.CheckY0, cs: this.CheckStep, kx: this.ClickX, ky: this.ClickY0, ks: this.ClickStep
                , fx: this.FieldX, fy: this.FieldY, rx: this.FieldReadyX, ry: this.FieldReadyY
                , ic: [[675, 549], [735, 549], [675, 621], [735, 621]]
                , pr: [[6, 0], [0, 10], [6, 10], [0, 20]]}
        b := this.baseSet
        ax := w / 1920
        ay := h / 1080
        this.resW := w, this.resH := h
        this.CheckX := Round(b.cx * ax), this.CheckY0 := Round(b.cy * ay), this.CheckStep := Round(b.cs * ay)
        this.ClickX := Round(b.kx * ax), this.ClickY0 := Round(b.ky * ay), this.ClickStep := Round(b.ks * ay)
        this.FieldX := Round(b.fx * ax), this.FieldY := Round(b.fy * ay)
        this.FieldReadyX := Round(b.rx * ax), this.FieldReadyY := Round(b.ry * ay)
        for nm, arr in Map("IconPts", b.ic, "Probe", b.pr) {
            out := []
            for p in arr
                out.Push([Round(p[1] * ax), Round(p[2] * ay)])
            this.%nm% := out
        }
    }

    static SX(v) => Round(v * this.resW / 1920)
    static SY(v) => Round(v * this.resH / 1080)
    static Pass() {
        ; Only the row we clicked can confirm a delayed selection.
        if this.pendingRow >= 0 {
            if A_TickCount >= this.pendUntil
                this.pendingRow := -1
            else if this.RowTaken(this.pendingRow) {
                this.GoToField(this.pendingRow)
                return
            }
        }
        if this.useSnap
            this.Snap()
        loop this.Cards {
            k := A_Index - 1
            if k = this.pendingRow && A_TickCount < this.retryAt
                continue
            c := this.Col(k, 0, 0)
            if this.IsSkip(c)
                continue
            loose := k = 0 && this.Near(c, this.Main, this.LooseTol) && !this.EmptyIcon()
            if !loose && (!this.Near(c, this.Main, this.MainTol) || !this.Probes(k))
                continue
            this.Grab(k)
            return
        }
    }

    static RowTaken(k) => this.IsTaken(this.Px(this.CheckX, this.CheckY0 + this.CheckStep * k))

    static EmptyIcon() {
        n := 0
        for p in this.IconPts {
            try c := this.Px(p[1], p[2])
            catch
                return true
            r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
            lo := Min(r, g, b), hi := Max(r, g, b)
            if lo >= 90 && hi <= 190 && hi - lo <= 14
                n++
        }
        return n >= 3
    }

    static Probes(k) {
        for p in this.Probe {
            try c := this.Col(k, p[1], p[2])
            catch
                return false
            if !this.Near(c, this.Main, this.MainTol)
                return false
        }
        return true
    }

    static Grab(k) {
        cy := this.CheckY0 + this.CheckStep * k
        my := this.ClickY0 + this.ClickStep * k
        loop 80 {
            clicked := A_Index
            if !this.Active()
                return
            MouseClick("left", this.ClickX, my, 1, 0)
            Sleep(this.ClickGap)
            c := this.Px(this.CheckX, cy)
            if this.IsTaken(c) {
                this.GoToField(k)
                return
            }
            if !this.Near(c, this.Main, this.MainTol + 6)
                break
        }
        this.pendingRow := k
        this.retryAt := A_TickCount + (clicked >= 80 ? 1600 : 600)
        this.pendUntil := A_TickCount + this.PendMax
    }

    static IsSkip(c) {
        return this.IsTaken(c) || this.IsYellow(c) || this.Near(c, this.Green)
    }

    static IsTaken(c) {
        r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
        return this.Near(c, this.Taken) || this.Near(c, 0xE31C59)
            || (r > g + 40 && r > b + 40 && !this.IsYellow(c))
    }

    static IsYellow(c) {
        r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
        return r >= 150 && g >= 120 && b < Min(r, g) - 60 && Abs(r - g) <= 90
    }

    static Near(c, ref, tol := 8) {
        return Abs(((c >> 16) & 0xFF) - ((ref >> 16) & 0xFF)) <= tol
            && Abs(((c >> 8) & 0xFF) - ((ref >> 8) & 0xFF)) <= tol
            && Abs((c & 0xFF) - (ref & 0xFF)) <= tol
    }

    static FieldReady() {
        try {
            c := this.Px(this.FieldReadyX, this.FieldReadyY)
        } catch
            return false
        r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
        return r >= 0x0E && r <= 0x1E && Abs(r - g) <= 2 && Abs(g - b) <= 2
    }
    static WaitField(ms) {
        end := A_TickCount + ms
        while A_TickCount < end {
            if !this.Active()
                return false
            if this.FieldReady() {
                Sleep(5)
                if this.FieldReady()
                    return true
            }
            Sleep(2)
        }
        return false
    }

    static GoToField(k) {
        this.pendingRow := -1
        if !this.WaitField(this.ReadyMax) {
            if this.on
                this.StopSearch("поле ответа не найдено за 6 секунд")
            return
        }
        if !this.RowTaken(k)
            return this.StopSearch("не удалось подтвердить взятие репорта")
        if !this.Active()
            return
        MouseClick("left", this.FieldX, this.FieldY, 1, 0)
        untilTick := A_TickCount + this.WaitMax
        while A_TickCount < untilTick && this.Active(true)
            Sleep(15)
    }
}


class ChatBinds {
    static items := [], reg := Binds.KeyMap()
    static File => DATA_DIR "\chatbinds.ini"
    static CustomFile => DATA_DIR "\custombinds.ini"
    static HideFile => DATA_DIR "\hiddenbinds.ini"

    ; slot — постоянный номер в старых INI, независимо от порядка отображения.
    static defaults := [
        {slot:1, name:"Удалить транспорт", cmd:"/delveh", sendNow:true},
        {slot:2, name:"Вкл/выкл gm", cmd:"/gm", sendNow:true},
        {slot:3, name:"Вакцина", cmd:"/ainfect  0{Left 2}", sendNow:false},
        {slot:4, name:"ТП авто к себе", cmd:"/getcar ", sendNow:false},
        {slot:5, name:"ТП на метку", cmd:"/mtp", sendNow:true},
        {slot:6, name:"Воскресить игрока", cmd:"/rescue ", sendNow:false},
        {slot:7, name:"Убить игрока", cmd:"/hp  0{Left 2}", sendNow:false},
        {slot:8, name:"Вкл/выкл chide", cmd:"/chide", sendNow:true},
        {slot:9, name:"Вкл/выкл zzdebug", cmd:"/zzdebug", sendNow:true},
        {slot:10, name:"ТП игрока к себе", cmd:"/gh ", sendNow:false},
        {slot:11, name:"Выкл слежку", cmd:"/specoff", sendNow:true},
        {slot:12, name:"Отключить погоду", cmd:"/setweatherlocal extrasunny", sendNow:true},
        {slot:13, name:"Включить день", cmd:"/settimelocal 10 00 00", sendNow:true}
    ]

    static Load(migrate := true) {
        this.items := []
        defs := this.defaults
        current := FileExist(this.File)
        custom := current ? this.File : this.CustomFile
        hidden := current ? this.File : this.HideFile
        legacyCount := current ? -1 : ReadInt("Chat Binds", "Count", -1)
        for def in defs {
            d := def.Clone()
            d.builtIn := true
            d.hide := IniRead(hidden, current ? "Hidden" : "Binds", "Hide" d.slot, "0") = "1"
            this.items.Push(d)
        }
        customCount := FileExist(custom) ? IniRead(custom, "Binds", "Count", 0) : -1
        customCount := IsInteger(customCount) ? Integer(customCount) : 0
        if customCount >= 0 {
            loop Min(customCount, 100 - defs.Length) {
                name := IniRead(custom, "Binds", "Name" A_Index, "")
                cmd := IniRead(custom, "Binds", "Command" A_Index, "")
                mode := IniRead(custom, "Binds", "SendNow" A_Index, "1")
                hide := IniRead(custom, "Binds", "Hide" A_Index, "0") = "1"
                if name != "" && cmd != ""
                    this.items.Push({name: name, cmd: cmd, key: "", sourceIndex: defs.Length + A_Index, builtIn: false, sendNow: mode = "1", hide: hide})
            }
        } else if legacyCount >= 0 {
            loop Min(legacyCount, 100) {
                builtIn := IniRead(INI_FILE, "Chat Binds", "Builtin" A_Index, "")
                if builtIn = "1" || (builtIn = "" && A_Index <= defs.Length)
                    continue
                name := IniRead(INI_FILE, "Chat Binds", "Name" A_Index, "")
                cmd := IniRead(INI_FILE, "Chat Binds", "Command" A_Index, "")
                mode := IniRead(INI_FILE, "Chat Binds", "SendNow" A_Index, "")
                if name != "" && cmd != ""
                    this.items.Push({name: name, cmd: cmd, key: "", sourceIndex: A_Index, builtIn: false
                        , sendNow: mode = "" ? !RegExMatch(cmd, "\{Left \d+\}$") : mode = "1", hide: false})
            }
        }
        clearedKey := false
        for i, d in this.items {
            slot := d.builtIn ? d.slot : d.sourceIndex
            key := current ? IniRead(this.File, "Keys", "Key" slot, "")
                : IniRead(INI_FILE, "Chat Bind Keys", "Key" slot, Chr(1))
            if !current && key = Chr(1)
                key := IniRead(INI_FILE, "Chat Binds", "Key" slot, "")
            d.key := LatinKey.Normalize(key)
            if d.hide && d.key != "" {
                d.key := ""
                clearedKey := true
            }
        }
        ; Keep old files untouched so older versions still work after an update rollback.
        if migrate && (clearedKey || (!current && (legacyCount >= 0 || FileExist(custom)
            || FileExist(hidden) || (FileExist(INI_FILE) && ReadSection(INI_FILE, "Chat Bind Keys") != ""))))
            this.Save(false)
    }

    static Save(applyKeys := true) {
        try SaveIni(this.File, temp => this.WriteItems(temp, this.defaults.Length))
        catch as err {
            if applyKeys
                this.Load(false)
            return SaveError("чат-бинды", err)
        }
        if applyKeys
            this.Apply()
        return true
    }

    static WriteItems(temp, count) {
        ; Count=0 prevents deleted bindings from being imported again.
        IniWrite(this.items.Length - count, temp, "Binds", "Count")
        for i, d in this.items {
            slot := d.builtIn ? d.slot : i
            if !d.hide && d.key != ""
                IniWrite(d.key, temp, "Keys", "Key" slot)
            if d.builtIn {
                if d.hide
                    IniWrite(1, temp, "Hidden", "Hide" slot)
                continue
            }
            n := i - count
            IniWrite(d.name, temp, "Binds", "Name" n)
            IniWrite(d.cmd, temp, "Binds", "Command" n)
            IniWrite(d.sendNow ? 1 : 0, temp, "Binds", "SendNow" n)
            IniWrite(d.hide ? 1 : 0, temp, "Binds", "Hide" n)
        }
    }

    static Apply() => Binds.ApplyItems(this, HotCond("chatBindsGame", (*) => GameActive()), item => !item.hide)

    static Run(i, *) {
        if !this.items.Has(i) || !GameActive()
            return
        item := this.items[i]
        if item.builtIn && item.cmd = "/specoff" {
            Act_SpecOff()
            return
        }
        guard := ChatInput.Take()
        if !guard
            return
        cmd := item.cmd
        left := 0
        if RegExMatch(cmd, "\{Left (\d+)\}$", &m) {
            left := Min(Integer(m[1]), 20)
            cmd := SubStr(cmd, 1, StrLen(cmd) - StrLen(m[0]))
        }
        GameSend("{sc014}")
        Sleep(300)
        GameText(cmd)
        if item.sendNow
            GameInput("{Enter}")
        else if left
            GameInput("{Left " left "}")
    }
}

; ===== Макросы: свой текст / команды на любую клавишу (как «Бинды» в S Tools) =====
class MyBinds {
    static RowPitch := 118
    static shareBtn := 0, editorShare := 0
    static items := [], reg := Binds.KeyMap(), sel := 0, saveTm := 0, dirty := false
    static MaxBinds := 50
    static Types := [["chat", "Команда в чат"], ["line", "Текст + Enter"], ["text", "Текст"], ["trigger", "Текст триггера"], ["open", "Открыть чат (T)"]
        , ["enter", "Нажать Enter"], ["key", "Нажать клавишу"], ["wait", "Пауза, мс"]]
    static NoVal := Map("open", 1, "enter", 1)
    static capIH := 0
    static File => DATA_DIR "\mybinds.ini"
    static cv := 0, st := 0, off := 0, hot := 0, hotKind := ""
    static query := 0, filterSeg := 0, nameE := 0, keyF := 0, repT := 0
    static rows := [], editor := [], addStepBtn := 0
    static stepTop := 268, stepBottom := 510
    static stepHeight => this.stepBottom - this.stepTop
    static stepOff := 0, stepMax := 0, stepOwner := 0, stepThumb := 0

    ; ---------- данные ----------
    static TypeName(t) {
        for d in this.Types {
            if d[1] = t
                return d[2]
        }
        return this.Types[2][2]
    }

    static Enc(t) {
        t := StrReplace(StrReplace(StrReplace(t, "\", "\\"), "`r", ""), "`n", "\n")
        ; INI strips trailing spaces. Escape only the final run.
        trimmed := RTrim(t, " ")
        return trimmed StrReplace(SubStr(t, StrLen(trimmed) + 1), " ", "\s")
    }

    static Dec(t) => DecodeEscapes(t, "s", " ")

    static readFailed := false
    static loadWarning := "Файл mybinds.ini повреждён или недоступен. Сохранение макросов отключено. Проверьте файл и перезапустите биндер."

    static Init() {
        this.Load()
        if this.readFailed
            MsgBox(this.loadWarning, "Макросы", "Icon!")
        OnExit(MyBinds.Flush.Bind(MyBinds))
    }

    static Load() {
        this.readFailed := false
        this.items := []
        f := this.File
        if !FileExist(f)
            return
        try this.items := this.ReadItems(f)
        catch {
            this.readFailed := true
        }
    }

    static LegacyTriggerKey(key) => key == "Команды|/rskin" ? "Команды|/rsk" : key

    static ReadItems(f) {
        items := []
        n := IniRead(f, "Binds", "Count")
        if !IsInteger(n) || n < 1 || n > this.MaxBinds
            throw Error("Некорректное количество макросов")
        nextKey := "Steps" (n + 1)
        if IniRead(f, "Binds", nextKey, "") != "" || IniRead(f, "Binds", nextKey "_1", "") != ""
            throw Error("Количество макросов не совпадает с записями")
        loop Integer(n) {
            enabled := IniRead(f, "Binds", "On" A_Index, "1")
            report := IniRead(f, "Binds", "Report" A_Index, "0")
            if !RegExMatch(enabled, "^[01]$") || !RegExMatch(report, "^[01]$")
                throw Error("Некорректные флаги макроса")
            b := {name: IniRead(f, "Binds", "Name" A_Index, ""), key: LatinKey.Normalize(IniRead(f, "Binds", "Key" A_Index, ""))
                , on: enabled = "1", report: report = "1", steps: []}
            stepKey := "Steps" A_Index
            data := IniRead(f, "Binds", stepKey, "")
            expected := IniRead(f, "Binds", stepKey "_Length", "")
            if data = "" {
                loop {
                    part := IniRead(f, "Binds", stepKey "_" A_Index, "")
                    if part = ""
                        break
                    if StrLen(part) < 3 || SubStr(part, 1, 1) != "|" || SubStr(part, -1) != "|"
                        throw Error("Повреждён фрагмент макроса")
                    data .= SubStr(part, 2, -1)
                }
            }
            if data = "" || (expected != "" && StrLen(data) != expected)
                throw Error("Неполная запись макроса")
            for ln in StrSplit(this.Dec(data), "`n") {
                p := InStr(ln, "|")
                if !p
                    throw Error("Повреждён шаг макроса")
                t := SubStr(ln, 1, p - 1)
                ; В старых макросах начисление могло быть отдельным шагом.
                if t = "rep" {
                    b.report := true
                    continue
                }
                if !RegExMatch(t, "^(chat|line|text|trigger|open|enter|key|wait)$")
                    throw Error("Неизвестный шаг макроса")
                value := SubStr(ln, p + 1)
                if t = "trigger"
                    value := this.LegacyTriggerKey(value)
                b.steps.Push({t: t, v: t = "key" ? LatinKey.Normalize(value) : value})
            }
            if !b.steps.Length
                b.steps.Push({t: "line", v: ""})
            items.Push(b)
        }
        return items
    }

    static WriteItems(temp) {
        if !this.items.Length
            return
        IniWrite(this.items.Length, temp, "Binds", "Count")
        for i, b in this.items {
            IniWrite(b.name, temp, "Binds", "Name" i)
            IniWrite(b.key, temp, "Binds", "Key" i)
            IniWrite(b.on ? 1 : 0, temp, "Binds", "On" i)
            IniWrite(b.report ? 1 : 0, temp, "Binds", "Report" i)
            s := ""
            for st in b.steps
                s .= (s = "" ? "" : "`n") st.t "|" st.v
            ; Keep short macros compatible. Wrap chunks so INI preserves spaces and quotes.
            data := this.Enc(s)
            stepKey := "Steps" i
            IniWrite(StrLen(data), temp, "Binds", stepKey "_Length")
            if StrLen(data) <= 16000 {
                IniWrite(data, temp, "Binds", stepKey)
                continue
            }
            pos := 1
            while pos <= StrLen(data) {
                part := SubStr(data, pos, 16000)
                if (Ord(SubStr(part, -1)) & 0xFC00) = 0xD800
                    part := SubStr(part, 1, -1)
                IniWrite("|" part "|", temp, "Binds", stepKey "_" A_Index)
                pos += StrLen(part)
            }
        }
    }

    static Save(applyKeys := true) {
        if this.readFailed
            return false
        this.dirty := true
        try SetTimer(this.saveTm, 0)
        try {
            SaveIni(this.File, temp => this.WriteItems(temp))
            this.dirty := false
        } catch as err {
            SaveError("макросы", err)
        }
        ; Keep key indices in sync even if a deletion is only in memory.
        if applyKeys
            this.Apply()
        return !this.dirty
    }

    static exitPending := false, discardOnce := false

    static Flush(reason, code) {
        if this.discardOnce {
            this.discardOnce := false
            return false
        }
        if this.exitPending
            return true
        if !this.dirty || this.Save(false)
            return false
        ; OnExit cannot wait for GUI events. Cancel this exit and ask on the next tick.
        if !TrgPrompt.g {
            this.exitPending := true
            SetTimer(() => MyBinds.AskDiscard(reason, code), -1)
        }
        return true
    }

    static AskDiscard(reason, code) {
        if TrgPrompt.g {
            this.exitPending := false
            return
        }
        if !DllCall("IsWindowVisible", "Ptr", Settings.g.Hwnd) || DllCall("IsIconic", "Ptr", Settings.g.Hwnd)
            Settings.Show()
        owner := DllCall("GetLastActivePopup", "Ptr", Settings.g.Hwnd, "Ptr")
        parent := GuiFromHwnd(owner)
        TrgPrompt.Open("Ошибка сохранения макросов", "Не удалось сохранить макросы. При выходе последние изменения будут потеряны."
            , reason = "Reload" ? "Перезапустить без сохранения" : "Выйти без сохранения", "power"
            , () => this.DiscardAndExit(reason, code), false, parent, () => (MyBinds.exitPending := false))
    }

    static DiscardAndExit(reason, code) {
        this.exitPending := false
        this.discardOnce := true
        try {
            if reason = "Reload"
                Reload()
            else
                ExitApp(code)
        } finally {
            this.discardOnce := false
        }
    }

    static QueueSave() {
        this.dirty := true
        if !this.saveTm
            this.saveTm := () => MyBinds.Save()
        SetTimer(this.saveTm, -400)
    }

    ; Записать клавишу для шага «Нажать клавишу»: человек просто жмёт нужную кнопку
    static StopCapture() {
        if this.capIH
            this.capIH.Stop()
    }

    static CaptureKey(i) {
        if this.capIH
            return
        step := this.Cur().steps[i]
        Toast("Нажмите клавишу или сочетание (Esc - отмена)", 2500)
        Suspend(true)
        ih := InputHook("")
        ih.KeyOpt("{All}", "NS")
        ih.KeyOpt("{LCtrl}{RCtrl}{LAlt}{RAlt}{LShift}{RShift}{LWin}{RWin}", "-S")
        ih.OnKeyDown := (h, vk, sc) => MyBinds.CapDown(h, vk, sc, i, step)
        ih.Timeout := 8
        ih.OnEnd := (h) => (Suspend(false), MyBinds.capIH := 0)
        this.capIH := ih
        ih.Start()
    }

    static CapDown(h, vk, sc, i, step) {
        name := LatinKey.Capture(vk, sc)
        if name = ""
            return
        h.Stop()
        if name = "Escape"
            return
        if StrLen(name) = 1
            name := StrUpper(name)
        key := LatinKey.Pretty(LatinKey.Modifiers("P") name)
        SetTimer(() => MyBinds.SetStepKey(i, step, key), -1)
    }

    static SetStepKey(i, step, k) {
        b := this.Cur()
        if !b || !b.steps.Has(i) || b.steps[i] != step || step.t != "key"
            return
        step.v := k
        this.Refresh()
        this.Save()
    }

    ; ---------- клавиши ----------
    static Apply() => Binds.ApplyItems(this, HotCond("myBindsGame", (*) => GameActive()), item => item.on)

    static Run(i, *) {
        if this.items.Has(i) && this.items[i].on
            this.Exec(this.items[i])
    }

    static RenameTrigger(oldKey, newKey) {
        changed := false
        for b in this.items {
            for st in b.steps {
                if st.t = "trigger" && st.v == oldKey {
                    st.v := newKey
                    changed := true
                }
            }
        }
        if changed
            this.QueueSave()
    }

    static FindLinkedTrigger(key) {
        for it in TrgStore.All {
            if (!it.fn || it.live) && (it.cat "|" it.trig) == key
                return it
        }
        return 0
    }

    static ResolveTrigger(key) {
        it := this.FindLinkedTrigger(key)
        if !it
            return 0
        reply := GenderReply(it)
        return {t: it.sendNow ? "line" : "text", v: Fill(reply), linked: true, template: reply}
    }

    static NeedsConfirmation(steps, i, step) {
        return step && step.t = "text" && step.v != "" && i < steps.Length && steps[i + 1].t != "enter"
    }

    static DraftFocusChanged(ih, game, hook, event, hwnd, *) {
        if hwnd != game && ih.InProgress
            ih.Stop()
    }

    static MacroNotice(b, state, next := 0, total := 0) {
        name := Trim(b.name) = "" ? "Без названия" : Trim(b.name)
        if StrLen(name) > 48
            name := SubStr(name, 1, 47) "…"
        ; UI.Frame takes Windows COLORREF (BGR).
        switch state {
        case "waiting":
            return Toast("Ожидание отправки сообщения`nEnter - продолжить · Esc - отменить", 0, 0x15CCFA, name)
        case "continue":
            return Toast("Сообщение отправлено. Выполняется шаг " next " из " total ".", 2200, 0x99D334, name)
        case "cancel":
            return Toast("Выполнение отменено пользователем.", 3000, 0x7171F8, name)
        case "focus":
            return Toast("Выполнение остановлено. Окно GTA V неактивно.", 3000, 0x3C92FB, name)
        }
    }

    static CheckFocus(b) {
        if GameActive()
            return true
        this.MacroNotice(b, "focus")
        return false
    }

    static SendStep(st, b) {
        if st.HasOwnProp("linked")
            return TrgStore.SendParts(st.v, 0, b)
        SendInput("{Text}" st.v)
        return true
    }

    static SendDraftAndWait(st, b, next, total) {
        game := GameActive()
        if !game {
            this.MacroNotice(b, "focus")
            return false
        }
        ; Pass keys through to GTA, ignore scripted input and store no typed text.
        ih := InputHook("V L0 I1", "{Enter}{NumpadEnter}{Escape}")
        cb := CallbackCreate(this.DraftFocusChanged.Bind(this, ih, game), "", 7)
        hook := 0, notice := 0
        try {
            ; EVENT_SYSTEM_FOREGROUND, WINEVENT_OUTOFCONTEXT.
            hook := DllCall("User32\SetWinEventHook", "UInt", 3, "UInt", 3, "Ptr", 0,
                "Ptr", cb, "UInt", 0, "UInt", 0, "UInt", 0, "Ptr")
            if !hook {
                Toast("Не удалось отследить смену окна. Макрос остановлен.")
                return false
            }
            ih.Start()
            if GameActive() != game {
                this.MacroNotice(b, "focus")
                return false
            }
            if !this.SendStep(st, b)
                return false
            if ih.InProgress
                notice := this.MacroNotice(b, "waiting")
            ih.Wait()
            if ih.EndReason = "Stopped" || GameActive() != game {
                this.MacroNotice(b, "focus")
                return false
            }
            if ih.EndKey != "Enter" && ih.EndKey != "NumpadEnter" {
                this.MacroNotice(b, "cancel")
                return false
            }
            this.MacroNotice(b, "continue", next, total)
            return true
        } finally {
            if notice
                Toast_Kill(notice)
            if ih.InProgress
                ih.Stop()
            if !hook || DllCall("User32\UnhookWinEvent", "Ptr", hook)
                CallbackFree(cb)
        }
    }

    static Prepare(b) {
        steps := []
        for st in b.steps {
            step := st.Clone()
            if st.t = "trigger" {
                step := this.ResolveTrigger(st.v)
                if step && TrgStore.MissingContact(step.template)
                    return false
                if !step || step.v = "" {
                    Toast("Выберите триггер заново в шаге " A_Index)
                    return false
                }
            } else if st.t = "key" {
                step.v := LatinKey.Parse(st.v, true)
                if step.v = "" {
                    Toast("Шаг " A_Index " — укажите корректную клавишу")
                    return false
                }
            } else if st.t = "wait" {
                step.v := Cfg.ReadDelay(st.v, "Шаг " A_Index)
                if step.v < 0
                    return false
            }
            steps.Push(step)
        }
        return steps
    }

    static Exec(b, test := false) {
        if !GameActive() {
            if test
                Toast("Тест отменён - окно GTA V не активно")
            return
        }
        guard := ChatInput.Take()
        if !guard
            return
        steps := this.Prepare(b)
        if !steps
            return
        open := false, acted := false
        for i, st in steps {
            if !this.CheckFocus(b)
                return
            v := st.v
            switch st.t {
            case "chat", "line":
                if v = ""
                    continue
                if st.t = "chat" && !open {
                    Send("{sc014}")
                    Sleep(300)
                }
                if !this.CheckFocus(b)
                    return
                if !this.SendStep(st, b)
                    return
                Sleep(60)
                if !this.CheckFocus(b)
                    return
                SendInput("{Enter}")
                Sleep(250)
                open := false
            case "text":
                if v = ""
                    continue
                if this.NeedsConfirmation(steps, i, st) {
                    if !this.SendDraftAndWait(st, b, i + 1, steps.Length)
                        return
                    open := false
                    Sleep(250)
                } else {
                    if !this.SendStep(st, b)
                        return
                    Sleep(60)
                }
            case "open":
                Send("{sc014}")
                Sleep(300)
                open := true
            case "enter":
                if !this.CheckFocus(b)
                    return
                SendInput("{Enter}")
                Sleep(150)
                open := false
            case "key":
                Send(v)
                Sleep(80)
                if InStr(v, "{Enter}") || InStr(v, "{Escape}")
                    open := false
            case "wait":
                Sleep(v)
                continue
            default:
                continue
            }
            acted := true
        }
        if acted && b.report && GameActive()
            Act_RepPlus()
    }

    static Share(single := false) {
        rows := []
        if single
            rows.Push({tx:"Экспорт этого макроса", ic:"upload", on:false, fn:() => this.ExportMacros(true)})
        rows.Push({tx:"Экспорт всех макросов", ic:"upload", on:false, fn:() => this.ExportMacros(false)})
        rows.Push({tx:"Импорт макросов", ic:"download", on:false, fn:() => this.ImportMacros()})
        CatMenu.Show(Settings.g, single ? this.editorShare : this.shareBtn, rows, 260)
    }

    static MacroJson(b, share := false) {
        out := '{"name":' Json.Q(b.name) ',"key":' Json.Q(b.key) ',"report":' (b.report ? "true" : "false") ',"steps":['
        for i, step in b.steps {
            out .= (i > 1 ? "," : "") '{"type":' Json.Q(step.t) ',"value":' Json.Q(step.v)
            if share && step.t = "trigger" {
                it := this.FindLinkedTrigger(step.v)
                if !it
                    throw Error("Не найден триггер: " step.v)
                out .= ',"trigger":{"txt":' Json.Q(it.txt) ',"female":' Json.Q(it.female)
                    . ',"sendNow":' (it.sendNow ? "true" : "false") '}'
            }
            out .= "}"
        }
        return out "]}"
    }

    static MacrosJson(items) {
        out := '{"macros":[`n'
        for i, b in items
            out .= (i > 1 ? ",`n" : "") this.MacroJson(b, true)
        return out "`n]}`n"
    }

    static ExportMacros(single) {
        if !this.items.Length
            return Toast("Нет макросов для экспорта")
        items := single ? [this.Cur()] : this.items
        name := single ? RegExReplace(items[1].name, '[\\/:*?"<>|\x00-\x1F]', "_") : "macros"
        try data := this.MacrosJson(items)
        catch as err
            return Toast("Не удалось сохранить макросы: " err.Message, 3200)
        UI.ExportJsonFile("MJBinder_" name, "Экспорт макросов", "Макросы", data,
            "Сохранено макросов: " items.Length)
    }

    static SharedTrigger(key, step, pending) {
        key := this.LegacyTriggerKey(key)
        if !step.Has("trigger") {
            if !this.FindLinkedTrigger(key)
                throw Error("В старом файле нет текста триггера " key ". Сначала импортируйте триггер")
            return key
        }
        source := step["trigger"], split := InStr(key, "|")
        if !split || !(source is Map)
            throw Error("Некорректная ссылка на триггер")
        cat := SubStr(key, 1, split - 1), trig := SubStr(key, split + 1)
        txt := source.Get("txt", ""), female := source.Get("female", ""), sendNow := source.Get("sendNow", 0)
        if !(txt is String) || !(female is String) || !(sendNow is Integer) || (sendNow != 0 && sendNow != 1)
            throw Error("Некорректные данные триггера " key)
        problem := TrgStore.FieldError(cat, trig, txt, female, female != "")
        if problem != ""
            throw Error(problem)
        loop {
            suffix := A_Index = 1 ? "" : "_" A_Index
            name := SubStr(trig, 1, 40 - StrLen(suffix)) suffix
            candidate := cat "|" name
            it := this.FindLinkedTrigger(candidate)
            if !it
                it := pending.Get(candidate, 0)
            if !it {
                pending[candidate] := {cat:cat, trig:name, txt:txt, female:female, sendNow:sendNow}
                return candidate
            }
            if it.txt == txt && it.female == female && it.sendNow = sendNow
                return candidate
        }
    }

    static ParseMacros(raw) {
        data := Json.Parse(raw)
        list := data is Map ? data.Get("macros", "") : ""
        if !(list is Array) || !list.Length
            throw Error("Нет списка макросов")
        seen := Map(), added := []
        added.pending := Map()
        added.pending.CaseSense := "On"
        seen.CaseSense := "On"
        for b in this.items
            seen[this.MacroJson(b)] := true
        for i, entry in list {
            if !(entry is Map) || !(entry.Get("steps", "") is Array)
                throw Error("Некорректный макрос №" i)
            steps := entry["steps"]
            if !steps.Length
                throw Error("В макросе №" i " нужен хотя бы один шаг")
            name := entry.Get("name", ""), key := entry.Get("key", "")
            if !(name is String) || !(key is String) || RegExMatch(name key, "\R")
                throw Error("Некорректное название или клавиша макроса №" i)
            b := {name:name, key:LatinKey.Normalize(key), on:false, report:entry.Get("report", false) = 1, steps:[]}
            if b.key != "" && LatinKey.Parse(LatinKey.Pretty(b.key)) = ""
                throw Error("Некорректная клавиша макроса №" i)
            for j, step in steps {
                if !(step is Map)
                    throw Error("Некорректный шаг №" j)
                t := step.Get("type", ""), v := step.Get("value", "")
                if !RegExMatch(t, "^(chat|line|text|trigger|open|enter|key|wait)\z") || !(v is String) || RegExMatch(v, "\R")
                    throw Error("Некорректный шаг №" j " в макросе №" i)
                if t = "key" {
                    v := LatinKey.Normalize(v)
                    if LatinKey.Parse(v, true) = ""
                        throw Error("Некорректная клавиша в макросе №" i ", шаг " j)
                } else if t = "wait" {
                    if Cfg.ReadDelay(v, "Шаг " j) < 0
                        throw Error("Пауза вне диапазона 0–" Cfg.MaxDelay " мс в макросе №" i ", шаг " j)
                } else if t = "trigger"
                    v := this.SharedTrigger(v, step, added.pending)
                b.steps.Push({t:t, v:v})
            }
            signature := this.MacroJson(b)
            if seen.Has(signature)
                continue
            seen[signature] := true
            added.Push(b)
        }
        if this.items.Length + added.Length > this.MaxBinds
            throw Error("Недостаточно места. Свободно макросов: " (this.MaxBinds - this.items.Length))
        return added
    }

    static ImportMacros() {
        Settings.g.Opt("+OwnDialogs")
        f := FileSelect(1, A_Desktop, "Импорт макросов", "Макросы (*.json)")
        if f = ""
            return
        try this.ImportData(FileRead(f, "UTF-8"))
        catch as err
            Toast("Не удалось импортировать макросы: " err.Message, 3500)
    }

    static AddSharedTriggers(pending) {
        created := []
        for key, it in pending
            created.Push(TrgStore.NewCustom(it.cat, it.trig, it.txt, it.female, it.sendNow, true))
        return created
    }

    static ImportData(raw) {
        if this.readFailed
            return Toast(this.loadWarning, 4000)
        added := this.ParseMacros(raw)
        if !added.Length && !added.pending.Count
            return Toast("Все макросы уже есть в списке")
        if added.pending.Count {
            created := TrgStore.Change([], () => this.AddSharedTriggers(added.pending))
            if !created
                return
        }
        oldCount := this.items.Length
        this.items.Push(added*)
        if !this.Save(false) {
            this.items.Length := oldCount
            if added.pending.Count
                TrgStore.Batch(created)
            return
        }
        if added.pending.Count {
            Settings.HsRefresh()
            TrgPage.Refresh()
        }
        this.Apply()
        this.sel := 0
        this.query.Value := ""
        UI.SegSet(this.filterSeg, 1)
        this.off := 1000000
        this.Refresh()
        Toast("Добавлено макросов: " added.Length ". Проверьте шаги и включите их вручную", 4500)
    }

    ; ---------- интерфейс (вкладка «Макросы» в разделе «Бинды») ----------
    static AddC(cs*) {
        for c in cs {
            Settings.pg.Push(c)
            Settings.grpMy.Push(c)
        }
    }

    static AddE(cs*) {
        for c in cs
            this.editor.Push(c)
        ; Refresh owns editor visibility, including the empty-list case.
        Settings.pages["binds"].Push(cs*)
    }

    static BuildUI() {
        g := Settings.g
        this.rows := [], this.editor := [], this.st := 0, this.hot := 0, this.hotKind := ""
        this.sel := 0
        this.nameE := 0, this.keyF := 0, this.repT := 0, this.stepThumb := 0, this.addStepBtn := 0
        this.stepOwner := 0, this.stepOff := 0, this.stepMax := 0
        search := UI.Input(g, 220, 130, 458, 36, "", "", false, Th.c.bg)
        this.query := search.edit
        this.query.searchFrame := search.frame.Hwnd
        SendMessage(0x1501, 1, StrPtr("Поиск по названию, триггеру или клавише"), this.query.Hwnd)
        this.query.OnEvent("Change", (*) => MyBinds.FilterList())
        this.filterSeg := UI.Seg(g, 220, 176, 360, 28, ["Все", "Включённые", "Отключённые"], 1, Th.c.bg)
        this.filterSeg.OnEvent("Click", (*) => MyBinds.FilterList())
        this.filterSeg.OnEvent("DoubleClick", (*) => MyBinds.FilterList())
        this.AddC(search.frame, search.edit, this.filterSeg)
        this.shareBtn := UI.Btn(g, 708, 174, 128, 32, "Поделиться", () => MyBinds.Share(), "io", Th.c.bg, "link")
        this.AddC(this.shareBtn)
        this.AddC(UI.Btn(g, 688, 130, 148, 36, "Новый макрос", () => MyBinds.New(), "p", Th.c.bg, "plus"))
        this.cv := g.Add("Text", "x220 y216 w616 h342 +0xE +0x100", "")
        this.cv.OnEvent("Click", (*) => MyBinds.Click())
        this.cv.OnEvent("DoubleClick", (*) => MyBinds.Click())
        Hover.Add(this.cv, (hot) => MyBinds.CvHover(hot), true)
        this.AddC(this.cv)
    }

    static BuildEditor() {
        g := Settings.g
        this.AddE(UI.Card(g, 220, 130, 616, 430, "Настройка макроса", ""))
        this.editorShare := UI.Btn(g, 570, 134, 126, 26, "Поделиться", () => MyBinds.Share(true), "io", Th.c.card, "link")
        this.AddE(this.editorShare)
        this.AddE(UI.Btn(g, 704, 134, 116, 26, "К списку", () => MyBinds.Back(), "g", Th.c.card, "back"))
        HotIf(HotCond("myBindEditor", (*) => Settings.g && Settings.cur = "binds" && Settings.bindTab = 2
            && MyBinds.sel && !CatMenu.visible && WinActive("ahk_id " Settings.g.Hwnd)))
        Hotkey("Escape", (*) => MyBinds.Back(), "On")
        HotIf()
        e := UI.Input(g, 236, 166, 584, 32, "", "", false, Th.c.card)
        this.nameE := e.edit
        DllCall("SendMessageW", "Ptr", e.edit.Hwnd, "UInt", 0x1501, "Ptr", 1, "Str", "Название макроса")
        e.edit.OnEvent("Change", (*) => MyBinds.NameChanged())
        this.AddE(e.frame, e.edit)
        this.keyF := UI.KeyField(g, 236, 208, 286, 30, "", Th.c.card, true, (c) => MyBinds.KeyChanged(), "Нажмите, чтобы назначить клавишу")
        this.repT := UI.Toggle(g, 534, 208, 286, 30, "+1 репорт", 0, Th.c.card, () => MyBinds.TogChanged())
        this.AddE(this.keyF, this.repT)
        this.AddE(UI.Label(g, 236, 246, 200, 18, "Шаги", Th.s.dim, "s9 bold", Th.s.card))
        this.stepThumb := g.AddText("x824 y" this.stepTop " w6 h" this.stepHeight " Hidden +0xE")
        Settings.pages["binds"].Push(this.stepThumb)

        this.addStepBtn := UI.Btn(g, 236, 518, 148, 30, "Шаг", () => MyBinds.StepAdd(), "g", Th.c.card, "plus")
        run := UI.Btn(g, 514, 518, 150, 30, "Проверить", () => MyBinds.Test(), "g", Th.c.card, "play")
        del := UI.Btn(g, 674, 518, 146, 30, "Удалить", () => MyBinds.Delete(), "g", Th.c.card, "trash")
        this.AddE(this.addStepBtn, run, del)
    }

    ; The shortest step is 26 px plus a 10 px gap. Allow a partial row at either edge.
    static PoolSize => Ceil(this.stepHeight / 36) + 1
    static RowFor(i) => this.rows[Mod(i - 1, this.PoolSize) + 1]
    static stepSizes := Map()

    static EnsureEditor(count) {
        count := Min(count, this.PoolSize)
        if this.editor.Length && this.rows.Length >= count
            return
        g := Settings.g
        controls := Settings.pages["binds"], skip := controls.Length
        UI.ToBack(Settings.snowBg)
        if !this.editor.Length
            this.BuildEditor()
        else
            ; Newly created rows start behind the existing editor background.
            UI.ToBack(this.editor[1])
        while this.rows.Length < count
            this.AddStepRow(g)
        UI.ApplyZ(controls, skip)
    }

    static AddStepRow(g) {
        slot := {index: 0}
        y := this.stepTop
        tb := UI.Btn(g, 236, y, 504, 26, "", (*) => MyBinds.StepType(slot.index), "g", Th.c.card)
        ve := UI.Input(g, 236, y + 32, 584, 40, "", "Multi Wrap -VScroll +0x40 -WantReturn", true, Th.c.card)
        ve.edit.OnEvent("Change", (*) => MyBinds.StepVal(slot.index))
        up := UI.Btn(g, 746, y, 22, 26, "↑", (*) => MyBinds.StepMove(slot.index, -1), "g", Th.c.card)
        dn := UI.Btn(g, 771, y, 22, 26, "↓", (*) => MyBinds.StepMove(slot.index, 1), "g", Th.c.card)
        dl := UI.Btn(g, 796, y, 24, 26, "", (*) => MyBinds.StepDel(slot.index), "g", Th.c.card, "close")
        hint := UI.Label(g, 240, y + 66, 576, 20, "Биндер будет ждать. Enter - отправить и продолжить, Esc - отменить макрос.", Th.s.dim, "s9 norm", Th.s.card, false)
        slot.type := tb, slot.val := ve.edit, slot.frame := ve.frame
        slot.up := up, slot.dn := dn, slot.del := dl, slot.hint := hint
        this.rows.Push(slot)
        Settings.pages["binds"].Push(tb, ve.frame, ve.edit, up, dn, dl, hint)
    }

    static Cur() => (this.sel && this.items.Has(this.sel)) ? this.items[this.sel] : 0

    ; Clip each native control to the step list, including partially visible rows.
    static PlaceStep(c, y, h) {
        if y >= this.stepBottom || y + h <= this.stepTop {
            c.Visible := false
            return
        }
        c.Move(, y)
        scale := A_ScreenDPI / 96
        top := Max(0, Round(this.stepTop * scale) - Round(y * scale))
        bottom := Round(this.stepBottom * scale) - Round(y * scale)
        region := DllCall("gdi32\CreateRectRgn", "Int", 0, "Int", top, "Int", 32767, "Int", bottom, "Ptr")
        if !DllCall("SetWindowRgn", "Ptr", c.Hwnd, "Ptr", region, "Int", true)
            DllCall("DeleteObject", "Ptr", region)
        c.Visible := true
    }

    static HideStep(r) {
        r.index := 0
        for c in [r.type, r.up, r.dn, r.del, r.frame, r.val, r.hint]
            c.Visible := false
    }

    static BindStep(r, b, i) {
        if DllCall("GetFocus", "Ptr") = r.val.Hwnd && r.index != i
            DllCall("SetFocus", "Ptr", Settings.g.Hwnd)
        r.index := 0
        stp := b.steps[i]
        linked := stp.t = "trigger"
        resolved := linked ? this.ResolveTrigger(stp.v) : 0
        r.waiting := this.NeedsConfirmation(b.steps, i, linked ? resolved : stp)
        label := this.TypeName(stp.t)
        if linked {
            label := "Триггер: " SubStr(stp.v, InStr(stp.v, "|") + 1)
            if resolved && resolved.t = "line"
                label .= " + Enter"
            else if !resolved
                label .= " (недоступен)"
        }
        UI.BtnSet(r.type, label)
        value := linked ? (resolved ? resolved.v : "") : stp.v
        if linked && value = ""
            value := "Триггер недоступен. Выберите другой."
        SendMessage(0xCF, linked, 0, r.val.Hwnd) ; EM_SETREADONLY
        if r.val.Value !== value
            r.val.Value := value
        this.SizeStep(r)
        cue := stp.t = "wait" ? "500" : stp.t = "chat" ? "/команда" : stp.t = "key" ? "Ctrl+C или F5"
            : this.NoVal.Has(stp.t) ? "-" : "Приветствую"
        DllCall("SendMessageW", "Ptr", r.val.Hwnd, "UInt", 0x1501, "Ptr", 1, "Str", cue)
        r.index := i
        return this.NoVal.Has(stp.t) ? 26 : 32 + r.height + (r.waiting ? 24 : 0)
    }

    static LayoutSteps(b, reveal := 0) {
        ; Use the minimum height until a row first enters the viewport.
        starts := [], total := 0
        for i, st in b.steps {
            starts.Push(total)
            total += this.stepSizes.Get(i, this.NoVal.Has(st.t) ? 26 : 64) + 10
        }
        starts.Push(total)
        this.starts := starts
        this.stepMax := Max(0, total - 10 - this.stepHeight)
        if b.steps.Has(reveal)
            this.stepOff := Min(starts[reveal], Max(this.stepOff, starts[reveal+1] - 10 - this.stepHeight))
        this.stepOff := Max(0, Min(this.stepMax, this.stepOff))
        this.PositionSteps(b, reveal)
    }

    static PositionSteps(b, reveal := 0) {
        offset := Gfx.Px(this.stepOff) * 96 / A_ScreenDPI
        starts := this.starts
        lo := 1, hi := b.steps.Length
        while lo < hi {
            mid := (lo + hi) // 2
            if starts[mid+1] - 10 <= offset
                lo := mid + 1
            else
                hi := mid
        }
        last := lo - 1, resized := false
        while last < b.steps.Length && starts[last+1] < offset + this.stepHeight {
            last++
            r := this.RowFor(last)
            if r.index != last {
                size := this.BindStep(r, b, last)
                this.stepSizes[last] := size
                if size != starts[last+1] - starts[last] - 10
                    resized := true
            }
        }
        if resized
            return this.LayoutSteps(b, reveal)
        for r in this.rows {
            i := r.index
            if i < lo || i > last {
                this.HideStep(r)
                continue
            }
            st := b.steps[i]
            r.start := starts[i], r.size := this.stepSizes[i]
            y := this.stepTop + r.start - offset
            for c in [r.type, r.up, r.dn, r.del]
                this.PlaceStep(c, y, 26)
            if r.waiting
                this.PlaceStep(r.hint, y + 36 + r.height, 20)
            else
                r.hint.Visible := false
            if this.NoVal.Has(st.t) {
                r.frame.Visible := false
                r.val.Visible := false
            } else {
                this.PlaceStep(r.frame, y + 32, r.height)
                this.PlaceStep(r.val, y + 38, r.height - 12)
            }
        }
        if this.stepMax {
            Gfx.SetImage(this.stepThumb, Gfx.Render(6, this.stepHeight,
                (cx) => Gfx.DrawListBar(cx, this.stepOff * cx.s, cx.h + this.stepMax * cx.s), Th.c.card))
        }
        this.stepThumb.Visible := this.stepMax > 0
    }

    static SizeStep(r) {
        ; EM_GETLINECOUNT includes soft wraps. Leave 8 units before the footer.
        lines := SendMessage(0xBA, 0, 0, r.val.Hwnd)
        lineH := UI.TextH(r.val) * 96 / A_ScreenDPI
        h := Min(this.stepHeight - 32 - (r.waiting ? 24 : 0), Max(32, Ceil(lines * lineH) + 14))
        if r.HasOwnProp("height") && r.height = h
            return
        r.height := h
        r.frame.Move(, , , h)
        r.val.Move(, , , h - 12)
        focused := DllCall("GetFocus", "Ptr") = r.val.Hwnd
        UI.InputDraw(r.frame, focused)
        if focused
            SendMessage(0xB7, 0, 0, r.val.Hwnd) ; EM_SCROLLCARET
    }

    static Refresh(reveal := 0) {
        if !this.cv || !Settings.g
            return
        shown := Settings.cur = "binds" && Settings.bindTab = 2
        if !this.items.Has(this.sel)
            this.sel := 0
        has := shown && this.sel > 0
        for c in Settings.grpMy
            c.Visible := shown && !has
        b := has ? this.items[this.sel] : 0
        if has
            this.EnsureEditor(b.steps.Length)
        else if !this.editor.Length
            return this.Draw()
        try {
            for c in this.editor
                c.Visible := has
            if this.stepOwner != b
                this.stepOff := 0
            this.stepOwner := b
            this.stepThumb.Visible := false
            this.stepSizes.Clear()
            for r in this.rows {
                r.index := 0
                if !has
                    this.HideStep(r)
            }
            if has {
                this.LayoutSteps(b, reveal)
                if this.nameE.Value !== b.name
                    this.nameE.Value := b.name
                UI.KeyVals[this.keyF.Hwnd] := b.key
                UI.KeyDraw(this.keyF)
                UI.TogVals[this.repT.Hwnd] := b.report ? 1 : 0
                UI.TogDraw(this.repT)
            }

        }
        this.Draw()
    }

    static TriggerLabel(b, limit := 2) {
        seen := Map(), names := ""
        for step in b.steps {
            if step.t != "trigger" || seen.Has(step.v)
                continue
            seen[step.v] := true
            if seen.Count > limit
                continue
            names .= (names = "" ? "" : ", ") SubStr(step.v, InStr(step.v, "|") + 1)
        }
        if seen.Count > limit
            names .= " +" (seen.Count - limit)
        return !seen.Count ? "Триггер не используется" : (seen.Count = 1 ? "Триггер: " : "Триггеры: ") names
    }

    static FilterList() {
        this.off := 0
        this.hot := 0
        this.Draw()
    }

    static Back() {
        this.StopCapture()
        this.sel := 0
        this.hot := 0
        Settings.SwitchSubTab(() => MyBinds.Refresh(), 126, 562)
    }

    static Draw() {
        if !this.cv || this.sel || Settings.cur != "binds" || Settings.bindTab != 2
            return
        try {
            this.cv.GetPos(, , &w, &h)
            q := Trim(this.query.Value)
            mode := UI.SegGet(this.filterSeg)
            st := {rows: [], labels: [], indices: [], off: this.off, hot: this.hot, hotKind: this.hotKind, sel: 0
                , emptyText: this.items.Length ? "Ничего не найдено" : "Нажмите «Новый макрос», чтобы добавить первый макрос"}
            for idx, b in this.items {
                if (mode = 2 && !b.on) || (mode = 3 && b.on)
                    continue
                label := this.TriggerLabel(b)
                if q != "" && !InStr(b.name, q, "Locale") && !InStr(this.TriggerLabel(b, b.steps.Length), q, "Locale") && !InStr(b.key = "" ? "Без клавиши" : LatinKey.Pretty(b.key), q, "Locale")
                    continue
                st.rows.Push(b)
                st.labels.Push(label)
                st.indices.Push(idx)
            }
            hb := Gfx.Render(w, h, (cx) => Gfx.DrawMyBinds(cx, st), Th.c.bg)
            this.off := st.off
            this.st := st
            Gfx.SetImage(this.cv, hb)
        }
    }

    static At() {
        if !this.st
            return [0, ""]
        p := UI.CursorIn(this.cv)
        for i, r in this.st.togs {
            if r && p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, "tog"]
        }
        for i, r in this.st.dels {
            if r && p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, "del"]
        }
        for i, r in this.st.rects {
            if p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return [i, ""]
        }
        return [0, ""]
    }

    static CvHover(hot) {
        if hot
            this.Tick()
        else {
            this.hot := 0, this.hotKind := ""
            this.Draw()
        }
    }

    static Tick() {
        try {
            a := this.At()
            if a[1] = this.hot && a[2] = this.hotKind
                return
            this.hot := a[1], this.hotKind := a[2]
            this.Draw()
        }
    }

    static Click() {
        if this.sel
            return
        a := this.At()
        if !a[1]
            return
        idx := this.st.indices[a[1]]
        if a[2] = "del"
            this.Delete(idx)
        else if a[2] = "tog" {
            b := this.items[idx]
            b.on := !b.on
            this.Save()
            this.Draw()
        } else {
            this.sel := idx
            this.stepOff := 0
            Settings.SwitchSubTab(() => MyBinds.Refresh(), 126, 562)
        }
    }

    static OnWheel(steps) {
        MouseGetPos(, , &win, &ctl, 2)
        if !this.cv || win != Settings.g.Hwnd
            return
        if this.sel {
            p := UI.CursorIn(Settings.g)
            scale := A_ScreenDPI / 96
            b := this.Cur()
            if !b || !this.stepMax || p[1] < 226 * scale || p[1] > 832 * scale
                || p[2] < this.stepTop * scale || p[2] > this.stepBottom * scale
                return
            off := UI.ScrollOffset(this.stepOff, steps, 48, this.stepMax)
            oldPixel := Gfx.Px(this.stepOff)
            this.stepOff := off
            if Gfx.Px(off) = oldPixel
                return 0
            ; Paint the native edits and their frames together after clipping.
            hwnd := Settings.g.Hwnd
            previous := A_IsCritical
            Critical()
            try {
                DllCall("SendMessageW", "Ptr", hwnd, "UInt", 0xB, "Ptr", 0, "Ptr", 0)
                try this.PositionSteps(b)
                finally DllCall("SendMessageW", "Ptr", hwnd, "UInt", 0xB, "Ptr", 1, "Ptr", 0)
                rc := Buffer(16)
                NumPut("Int", Gfx.Px(226), "Int", Gfx.Px(this.stepTop), "Int", Gfx.Px(832), "Int", Gfx.Px(this.stepBottom), rc)
                DllCall("RedrawWindow", "Ptr", hwnd, "Ptr", rc, "Ptr", 0, "UInt", 0x185)
                Hover.Queue()
            } finally Critical(previous)
            return 0
        }
        if ctl != this.cv.Hwnd
            return
        UI.ScrollRows(this, steps, this.RowPitch)
        return 0
    }

    static New() {
        if this.readFailed
            return Toast(this.loadWarning, 4000)
        if this.items.Length >= this.MaxBinds {
            Toast("Максимум " this.MaxBinds " макросов")
            return
        }
        this.items.Push({name: "Новый макрос", key: "", on: true, report: false, steps: [{t: "line", v: "Приветствую"}]})
        this.sel := this.items.Length
        this.query.Value := ""
        UI.SegSet(this.filterSeg, 1)
        this.off := 1000000
        this.Save()
        this.Refresh()
        try {
            this.nameE.Focus()
            DllCall("SendMessageW", "Ptr", this.nameE.Hwnd, "UInt", 0xB1, "Ptr", 0, "Ptr", -1)
        }
    }

    static Delete(i := 0) {
        if !i
            i := this.sel
        if !this.items.Has(i)
            return
        this.StopCapture()
        b := this.items[i]
        name := Trim(b.name) = "" ? "Без названия" : b.name
        TrgPrompt.Open("Удаление макроса", "Удалить макрос «" name "»?", "Удалить", "trash", () => this.ConfirmDelete(i, b))
    }

    static ConfirmDelete(i, b) {
        if !this.items.Has(i) || this.items[i] != b
            return
        this.items.RemoveAt(i)
        this.Save()
        if this.sel {
            this.Back()
            return
        }
        this.hot := 0, this.hotKind := ""
        this.Draw()
    }

    static NameChanged() {
        b := this.Cur()
        if !b || b.name == this.nameE.Value
            return
        b.name := this.nameE.Value
        this.Draw()
        this.QueueSave()
    }

    static KeyChanged() {
        b := this.Cur()
        if !b
            return
        b.key := UI.KeyGet(this.keyF)
        this.Save()
        this.Draw()
    }

    static TogChanged() {
        b := this.Cur()
        if !b
            return
        b.report := UI.TogGet(this.repT) ? true : false
        this.Save()
        this.Draw()
    }

    static StepType(i, *) {
        b := this.Cur()
        if !b || !b.steps.Has(i)
            return
        static icons := Map("chat", "term", "line", "upload", "text", "pencil", "open", "msg"
            , "enter", "back", "key", "keys", "wait", "reload", "trigger", "search")
        items := []
        for d in this.Types
            items.Push({tx: d[2], ic: icons[d[1]], on: d[1] = b.steps[i].t
                , fn: MyBinds.PickType.Bind(MyBinds, i, d[1])})
        CatMenu.Show(Settings.g, this.RowFor(i).type, items)
    }

    static PickType(i, t, *) {
        b := this.Cur()
        if !b || !b.steps.Has(i)
            return
        if t = "trigger" {
            TrgPage.PickForBind(i, b)
            return
        }
        old := b.steps[i].t
        b.steps[i].t := t
        if old = "trigger" || this.NoVal.Has(t) || (t != old && (t = "key" || old = "key" || t = "wait" || old = "wait"))
            b.steps[i].v := ""
        this.Refresh(i)
        this.QueueSave()
        if t = "key"
            this.CaptureKey(i)
    }

    static StepVal(i, *) {
        b := this.Cur()
        if !b || !b.steps.Has(i) || this.RowFor(i).index != i || b.steps[i].t = "trigger"
            return
        r := this.RowFor(i)
        v := RegExReplace(r.val.Value, "\R", " ")
        if b.steps[i].t = "key"
            v := LatinKey.Normalize(v)
        ; Each step occupies one line in mybinds.ini.
        if v !== r.val.Value {
            selection := SendMessage(0xB0, 0, 0, r.val.Hwnd)
            r.val.Value := v
            SendMessage(0xB1, selection & 65535, selection >> 16, r.val.Hwnd)
        }
        if b.steps[i].v == v
            return
        b.steps[i].v := v
        oldHeight := r.height
        wasWaiting := r.waiting
        r.waiting := this.NeedsConfirmation(b.steps, i, b.steps[i])
        this.SizeStep(r)
        this.stepSizes[i] := 32 + r.height + (r.waiting ? 24 : 0)
        if wasWaiting != r.waiting || oldHeight != r.height || r.start < this.stepOff || r.start + r.size > this.stepOff + this.stepHeight
            this.LayoutSteps(b, i)
        this.Draw()
        this.QueueSave()
    }

    static StepMove(i, d, *) {
        this.StopCapture()
        b := this.Cur()
        j := i + d
        if !b || !b.steps.Has(i) || !b.steps.Has(j)
            return
        t := b.steps[i], b.steps[i] := b.steps[j], b.steps[j] := t
        this.Refresh(j)
        this.QueueSave()
    }

    static StepDel(i, *) {
        this.StopCapture()
        b := this.Cur()
        if !b || !b.steps.Has(i)
            return
        if b.steps.Length <= 1
            b.steps[1] := {t: "line", v: ""}
        else
            b.steps.RemoveAt(i)
        this.Refresh()
        this.QueueSave()
    }

    static StepAdd() {
        b := this.Cur()
        if !b
            return
        b.steps.Push({t: "line", v: ""})
        this.Refresh(b.steps.Length)
        this.QueueSave()
        try this.RowFor(b.steps.Length).val.Focus()
    }

    static Test() {
        b := this.Cur()
        if !b || !this.Prepare(b)
            return
        if !this.Save()
            return
        Toast("Переключитесь в игру - макрос сработает через 3 секунды", 2800)
        SetTimer(() => MyBinds.Exec(b, true), -3000)
    }
}

class Binds {
    static reg := Binds.KeyMap()

    static KeyMap() {
        keys := Map()
        keys.CaseSense := "Off"
        return keys
    }
    static actions := Map(
        0, (*) => Popup.Toggle(),
        1, (*) => Act_Vhod(),
        2, (*) => Act_RepMinus(),
        3, (*) => Act_RepPlus(),
        4, (*) => Act_Strel(),
        5, (*) => Act_AR(),
        6, (*) => Act_Derb(),
        7, (*) => Act_Vb(),
        8, (*) => Act_Issue(),
        10, (*) => Act_FamStart(),
        11, (*) => Act_FamList(),
        12, (*) => Act_FamStop(),
        13, (*) => Act_FamContinue(),
        14, (*) => Act_FamDelete(),
        15, (*) => Act_FEventOn(),
        16, (*) => Act_FEventOff())

    static Apply() {
        wanted := this.KeyMap()
        for id, action in this.actions {
            key := id = 0 ? Cfg.MenuKey : Cfg.Keys.Get(id, "")
            if key != ""
                wanted[key] := action
        }
        if Cfg.ScannerKey != "" && !wanted.Has(Cfg.ScannerKey)
            wanted[Cfg.ScannerKey] := this.scanAction
        this.Sync(this, GameActive, wanted)
    }

    static scanAction := (*) => StaticScanner.FromGame()

    static ApplyItems(owner, context, enabled) {
        wanted := this.KeyMap()
        for i, item in owner.items
            if item.key != "" && enabled(item)
                wanted["$" item.key] := i
        this.Sync(owner, context, wanted)
    }

    static Sync(owner, context, wanted) {
        reg := owner.reg
        HotIf(context)
        try {
            for key in reg.Clone() {
                if !wanted.Has(key) {
                    try {
                        Hotkey(LatinKey.Physical(key), "Off")
                        reg.Delete(key)
                    }
                }
            }
            for key, action in wanted {
                if reg.Get(key, 0) = action
                    continue
                try {
                    callback := owner = Binds ? action : owner.Run.Bind(owner, action)
                    Hotkey(LatinKey.Physical(key), callback, "On")
                    reg[key] := action
                } catch {
                    Toast("Не удалось назначить клавишу: " LatinKey.Pretty(LTrim(key, "$")))
                }
            }
        } finally HotIf()
    }

    static Fixed() {
        HotIf()
        Hotkey("^F9", (*) => Reload(), "S")
        Hotkey("^F10", (*) => ExitApp(), "S")
        HotIf()
    }
}

class GameSession {
    static hwnd := 0, pid := 0

    static Check() {
        pid := ProcessExist("GTA5.exe")
        if !pid {
            this.hwnd := this.pid := AdminNotice.checkedPid := 0
            return false
        }
        if pid != AdminNotice.checkedPid {
            AdminNotice.checkedPid := pid
            if !A_IsAdmin && AdminNotice.IsElevated(pid)
                AdminNotice.Show()
        }
        ; WinExist also finds minimized windows. Wait for the game window during startup.
        game := WinExist("ahk_pid " pid)
        if !game || (game = this.hwnd && pid = this.pid) || A_IsSuspended
            return false

        ; Existing #UseHook hotkeys and hotstrings share these system hooks.
        InstallKeybdHook(true, true)
        InstallMouseHook(true, true)
        Hotstring("Reset")
        this.hwnd := game
        this.pid := pid
        return true
    }
}

SetupTray() {
    A_TrayMenu.Delete()
    A_TrayMenu.Add("Показать", (*) => Settings.Show())
    A_TrayMenu.Add("Быстрое меню", (*) => Popup.Open("main"))
    A_TrayMenu.Add("Перезагрузить", (*) => Reload())
    A_TrayMenu.Add("Скрыть", (*) => Settings.Hide())
    A_TrayMenu.Add("Закрыть", (*) => ExitApp())
    A_TrayMenu.Default := "Показать"
    A_IconTip := "Admin Binder"
}


; ════════════════════════════════════════════════════════════════════════
;  ПГО · Одежда (перенесено из Seattle Helpers)
; ════════════════════════════════════════════════════════════════════════

; ── сеть: асинхронный WinHttp, ответ читаем байтами и сами переводим из UTF-8 ──
class Net {
    static UA := "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"

    static Req(method, url, headers := "", timeout := 20000) {
        r := ComObject("WinHttp.WinHttpRequest.5.1")
        r.Open(method, url, true)
        r.SetTimeouts(timeout, timeout, timeout, timeout)
        r.SetRequestHeader("User-Agent", this.UA)
        if IsObject(headers) {
            for k, v in headers
                r.SetRequestHeader(k, v)
        }
        return r
    }

    static Text(r) {
        try {
            body := r.ResponseBody
            n := body.MaxIndex() + 1
            if n <= 0
                return ""
            p := 0
            DllCall("oleaut32\SafeArrayAccessData", "Ptr", ComObjValue(body), "Ptr*", &p)
            s := StrGet(p, n, "UTF-8")
            DllCall("oleaut32\SafeArrayUnaccessData", "Ptr", ComObjValue(body))
            return s
        }
        return ""
    }

    static Save(r, path) {
        body := r.ResponseBody
        n := body.MaxIndex() + 1
        if n < 64
            return false
        p := 0, temp := path ".part"
        if DllCall("oleaut32\SafeArrayAccessData", "Ptr", ComObjValue(body), "Ptr*", &p)
            return false
        try {
            ; The thumbnail service must return JPEG, even on HTTP 200.
            if NumGet(p, 0, "UShort") != 0xD8FF
                return false
            f := FileOpen(temp, "w", "UTF-8-RAW")
            try {
                if f.RawWrite(p, n) != n
                    return false
            } finally {
                f.Close()
            }
            FileMove(temp, path, 1)
            return true
        } finally {
            DllCall("oleaut32\SafeArrayUnaccessData", "Ptr", ComObjValue(body))
            if FileExist(temp)
                try FileDelete(temp)
        }
    }
}

; ════════════════════════════ ПГО · Одежда ════════════════════════════
class Pgo {
    static DIR => DATA_DIR "\clothes"
    static FILE => DATA_DIR "\clothes\catalog.txt"
    static CDN := "cdn.majestic-files.net/public/master/static/clothesImages/"
    static CATS := [["", "Все"], ["top", "Верх"], ["legs", "Низ"], ["undershirt", "Майки"], ["shoes", "Обувь"], ["head", "Головные уборы"]
        , ["mask", "Маски"], ["glasses", "Очки"], ["accessory", "Аксессуары"], ["bag", "Рюкзаки"], ["watch", "Часы"]
        , ["decal", "Нашивки"], ["ear", "Уши"], ["gloves", "Перчатки"]]
    static items := [], ts := "", busy := false, status := ""
    static sy := 0

    static loaded := false, autoUpdate := true

    static Init() {
        this.autoUpdate := IniRead(INI_FILE, "Pgo", "AutoUpdate", "1") = "1"
        try {
            f := FileOpen(this.FILE, "r", "UTF-8")
            ln := Trim(f.ReadLine(), " `r`n")
            f.Close()
            this.ts := this.LastCheck(ln)
        }
        this.timer := () => Pgo.AutoSync()
        this.AutoSync(true)
    }

    static LastCheck(stamp) {
        if !RegExMatch(stamp, "^\d{14}$")
            return ""
        checked := this.ts != "" ? this.ts : IniRead(INI_FILE, "Pgo", "LastCheckUTC", "")
        try {
            if checked >= stamp && DateDiff(A_NowUTC, checked, "Seconds") >= 0
                return checked
        }
        return stamp
    }

    static CatName(t) {
        for c in this.CATS {
            if c[1] = t
                return c[2]
        }
        return t
    }

    static Ensure() {
        if !this.loaded {
            this.Load()
            PgoPage.Refilter()
        }
    }

    static catalogHash := ""
    static Load() {
        this.loaded := true
        this.items := []
        this.catalogHash := ""
        try {
            txt := FileRead(this.FILE, "UTF-8")
            this.items := this.ParseCatalog(txt)
            this.catalogHash := this.Hash(txt)
            this.ts := this.LastCheck(SubStr(txt, 1, 14))
        } catch {
            this.ts := ""
        }
    }

    static ParseCatalog(txt) {
        if !RegExMatch(txt, "^[0-9]{14}\n")
            throw Error("неверный формат каталога")
        items := []
        for ln in StrSplit(txt, "`n", "`r") {
            if A_Index = 1
                continue
            f := StrSplit(ln, "`t")
            if f.Length != 5 || !RegExMatch(f[4], "^[01]$")
                throw Error("неверная строка каталога")
            x := []
            for tx in StrSplit(f[5], Chr(30)) {
                p := StrSplit(tx, Chr(31))
                if p.Length != 4 || !IsInteger(p[4]) || !RegExMatch(p[2], "i)^" PgoImg.FilePattern "$") || !RegExMatch(p[3], "^[01]$")
                    throw Error("неверная расцветка")
                x.Push([p[1], p[2], p[3] = "1", Integer(p[4]), this.Low(p[1])])
            }
            if !x.Length || !RegExMatch(f[1], "^[mf]$") || !RegExMatch(f[2], "^[A-Za-z0-9_-]+$") || !IsInteger(f[3])
                throw Error("неверная запись каталога")
            items.Push({g: f[1], t: f[2], d: f[3], n: f[4] = "1", x: x})
        }
        return items
    }

    static Low(s) => StrReplace(StrLower(s), "ё", "е")

    static Saved() {
        if this.ts = ""
            return "каталог ещё не загружен"
        count := this.loaded ? " · " this.Count() " вещей" : ""
        return "проверено " FormatTime(this.ts, "dd.MM HH:mm") " UTC" count (this.autoUpdate ? " · раз в 6 часов" : " · вручную")
    }

    static Count() => this.items.Length

    static RELEASES := "https://github.com/StickyEwoks/MJBinder-Catalog/releases"

    static Schedule(delay := 0) {
        SetTimer(this.timer, -(delay + Random(10000, 60000)))
    }

    static AutoSync(startup := false) {
        if !this.autoUpdate || this.busy
            return
        if this.ts != "" {
            left := 0
            try left := 21600 - DateDiff(A_NowUTC, this.ts, "Seconds")
            if left > 0 && left <= 21600 {
                this.Schedule(left * 1000)
                return
            }
        }
        if startup
            this.Schedule()
        else
            this.Sync(true)
    }

    static Hash(text) {
        n := StrPut(text, "UTF-8") - 1
        data := Buffer(n + 1), buf := Buffer(32), size := 32
        StrPut(text, data, "UTF-8")
        if !DllCall("Crypt32\CryptHashCertificate2", "WStr", "SHA256", "UInt", 0, "Ptr", 0,
            "Ptr", data, "UInt", n, "Ptr", buf, "UInt*", &size)
            throw OSError()
        hex := ""
        loop 32
            hex .= Format("{:02x}", NumGet(buf, A_Index - 1, "UChar"))
        return hex
    }

    static Sync(quiet := false) {
        if this.busy
            return
        SetTimer(this.timer, 0)
        this.busy := true
        this.sy := {quiet: quiet, tm: () => Pgo.Poll(), manifest: 0}
        try {
            this.Ensure()
            this.Request("/latest/download/manifest.json")
        } catch as e
            this.Done(false, e.Message)
    }

    static Request(path) {
        s := this.sy
        this.status := s.manifest ? "Загружаю каталог…" : "Проверяю каталог…"
        try PgoPage.Status()
        if !this.Count()
            try PgoPage.Draw()
        s.req := Net.Req("GET", this.RELEASES path, "", 30000)
        s.started := A_TickCount
        s.req.Send()
        SetTimer(s.tm, 150)
    }

    static Poll() {
        s := this.sy
        try {
            if !s.req.WaitForResponse(0) {
                if A_TickCount - s.started < 60000
                    return
                s.req.Abort()
                throw Error("истекло время ожидания")
            }
            if s.req.Status != 200
                throw Error("GitHub HTTP " s.req.Status)
            text := Net.Text(s.req)
            if !s.manifest {
                m := Json.Parse(text)
                if m["schema"] != 1 || !RegExMatch(m["tag"], "^catalog-[0-9]{14}$")
                    || !RegExMatch(m["sha256"], "^[a-f0-9]{64}$") || !IsInteger(m["items"]) || m["items"] < 2
                    throw Error("некорректный манифест")
                if this.catalogHash == m["sha256"] && this.Count() = m["items"]
                    return this.Done(false)
                s.manifest := m
                return this.Request("/download/" m["tag"] "/catalog.txt")
            }
            this.Install(text, s.manifest)
            this.Done(true)
        } catch as e
            this.Done(false, e.Message)
    }

    static Install(text, m) {
        if !(this.Hash(text) == m["sha256"]) || "catalog-" SubStr(text, 1, 14) != m["tag"]
            throw Error("не совпадает контрольная сумма или версия")
        items := this.ParseCatalog(text)
        if items.Length != m["items"]
            throw Error("каталог неполный")
        keep := Map(), keep.CaseSense := "Off"
        for it in items
            for x in it.x
                keep[x[2]] := true
        DirCreate(this.DIR)
        WriteTextFile(this.FILE, text, "UTF-8-RAW")
        this.items := items, this.loaded := true, this.catalogHash := m["sha256"]
        try PgoDlg.Close()
        try PgoImg.Reconcile(keep)
        try PgoPage.Refilter()
    }

    static Done(changed, reason := "") {
        s := this.sy
        SetTimer(s.tm, 0)
        if reason = "" {
            this.ts := A_NowUTC
            try IniWrite(this.ts, INI_FILE, "Pgo", "LastCheckUTC")
        }
        this.busy := false, this.sy := 0
        this.status := reason != "" && !this.Count() ? "Каталог недоступен. Повторите позже." : ""
        if this.autoUpdate
            this.Schedule(reason = "" ? 21600000 : 3600000)
        try PgoPage.Status()
        try PgoPage.Draw()
        if !s.quiet
            Toast(reason != "" ? "Каталог не обновлён: " reason
                : changed ? "Каталог обновлён: " this.Count() " вещей" : "Каталог актуален")
    }

    static WikiUrl(it, k) {
        x := it.x[k]
        return "https://wiki.majestic-rp.ru/ru/clothes/" (it.g = "m" ? "male" : "female") "/" it.t "/" it.d (x[4] ? "?texture=" x[4] : "")
    }
}

; ── фото одежды: качаем через wsrv.nl (отдаёт JPEG - его понимает GDI+, а WebP с CDN - нет) ──
class PgoImg {
    static FilePattern := "[a-z0-9_.-]+\.webp"
    static bmps := Map(), order := [], queue := [], active := [], failed := Map()
    static tm := 0, redraw := 0, MAX := 64

    static Path(h, w) => Pgo.DIR "\img\" RegExReplace(h, "[^\w.-]", "_") "_" w ".jpg"

    static Evict(i) {
        key := this.order.RemoveAt(i)
        if this.bmps.Has(key)
            DllCall("gdiplus\GdipDisposeImage", "Ptr", this.bmps.Delete(key))
    }

    static Reconcile(keep) {
        previous := A_IsCritical
        Critical()
        try {
            this.keep := keep
            this.failed.Clear()
            ; Освобождаем изображения, которые GDI+ держит открытыми.
            loop this.order.Length {
                i := this.order.Length - A_Index + 1
                key := this.order[i]
                if !keep.Has(StrSplit(key, "|")[1])
                    this.Evict(i)
            }
        } finally Critical(previous)
        dir := Pgo.DIR "\img"
        if !DirExist(dir) || InStr(FileExist(dir), "L") || InStr(FileExist(Pgo.DIR), "L")
            return
        loop files dir "\*.jpg", "F" {
            if !RegExMatch(A_LoopFileName, "i)^(" this.FilePattern ")_(200|420)\.jpg$", &m) || InStr(A_LoopFileAttrib, "L")
                continue
            if !keep.Has(m[1]) || A_LoopFileSize < 64
                try FileDelete(A_LoopFileFullPath)
        }
    }

    static keep := 0

    ; Не прерывать участок от Get до Draw: другой кадр может вытеснить этот bitmap.
    ; готовая картинка GDI+ или 0 (тогда ставим в очередь на загрузку)
    static Get(h, w) {
        if h = ""
            return 0
        key := h "|" w
        if this.bmps.Has(key)
            return this.bmps[key]
        path := this.Path(h, w)
        if FileExist(path) {
            bm := 0
            DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", path, "Ptr*", &bm)
            if bm {
                this.bmps[key] := bm
                this.order.Push(key)
                if this.order.Length > this.MAX
                    this.Evict(1)
                return bm
            }
            try FileDelete(path)
            this.failed[key] := this.failed.Get(key, 0) + 1
        }
        this.Want(h, w)
        return 0
    }

    static Want(h, w) {
        key := h "|" w
        if this.failed.Get(key, 0) >= 2
            return
        for q in this.queue {
            if q[1] = key
                return
        }
        for a in this.active {
            if a.key = key
                return
        }
        this.queue.Push([key, h, w])
        if this.queue.Length > 80
            this.queue.RemoveAt(1)
        if !this.tm {
            this.tm := () => PgoImg.Tick()
            SetTimer(this.tm, 50)
        }
    }

    static Tick() {
        i := this.active.Length
        while i >= 1 {
            a := this.active[i]
            done := false, ok := false
            try {
                if a.r.WaitForResponse(0) {
                    done := true
                    if a.r.Status = 200 && (!this.keep || this.keep.Has(a.h)) {
                        DirCreate(Pgo.DIR "\img")
                        ok := Net.Save(a.r, this.Path(a.h, a.w))
                    }
                }
            } catch
                done := true
            if !done && A_TickCount - a.t0 > 20000 {
                try a.r.Abort()
                done := true
            }
            if done {
                this.active.RemoveAt(i)
                if ok
                    this.Changed()
                else
                    this.failed[a.key] := this.failed.Get(a.key, 0) + 1
            }
            i--
        }
        while this.active.Length < 5 && this.queue.Length {
            q := this.queue.Pop()
            if this.keep && !this.keep.Has(q[2])
                continue
            url := "https://wsrv.nl/?url=" Pgo.CDN q[2] "&w=" q[3] "&output=jpg&q=82&bg=1b1b1f"
            try {
                r := Net.Req("GET", url, Map("Accept", "image/*"), 20000)
                r.Send()
                this.active.Push({r: r, key: q[1], h: q[2], w: q[3], t0: A_TickCount})
            } catch
                this.failed[q[1]] := this.failed.Get(q[1], 0) + 1
        }
        Critical() ; A new request must not arrive between the idle check and timer shutdown.
        if !this.active.Length && !this.queue.Length {
            SetTimer(this.tm, 0)
            this.tm := 0
        }
    }

    static Changed() {
        if !PgoPage.Visible() || !Settings.CanPaint()
            return
        if !this.redraw
            this.redraw := () => (PgoPage.Draw(), PgoDlg.DrawPhotos())
        SetTimer(this.redraw, -120)
    }

    ; рисует картинку внутри прямоугольника, сохраняя пропорции
    static Draw(gr, bm, x, y, w, h) {
        iw := 0, ih := 0
        DllCall("gdiplus\GdipGetImageWidth", "Ptr", bm, "UInt*", &iw)
        DllCall("gdiplus\GdipGetImageHeight", "Ptr", bm, "UInt*", &ih)
        if !iw || !ih
            return
        k := Min(w / iw, h / ih)
        dw := iw * k, dh := ih * k
        DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", gr, "Int", 7)
        DllCall("gdiplus\GdipDrawImageRect", "Ptr", gr, "Ptr", bm, "Float", x + (w - dw) / 2, "Float", y + (h - dh) / 2, "Float", dw, "Float", dh)
    }
}

class PgoPage {
    static filterMenu := 0, filterBtn := 0, sSeg := 0, chips := 0, chipSt := 0
    static sf := 0, q := 0, qFocus := false, gSeg := 0, cv := 0, sub := 0, upd := 0
    static g := "m", cat := "", state := 1, list := [], counts := Map(), off := 0, hot := 0
    static gridSt := 0, fT := 0

    static Build() {
        S := Settings, g := S.g
        S.BeginPage("pgo")
        S.pg.Push(UI.Label(g, S.X0, 56, 280, 30, "ПГО · Одежда", Th.s.hi, "s15 bold"))
        bottomY := S.H - S.STRIP
        this.sub := S.Lbl(S.X0, bottomY + 1, 430, S.STRIP - 1, "", UI.DIM, "s10 norm", UI.BAR)
        this.autoToggle := UI.Toggle(g, 504, 54, 170, 34, "Автообновление", Pgo.autoUpdate, Th.c.bg, () => PgoPage.ToggleAuto(), "switch")
        S.pg.Push(this.autoToggle)
        this.upd := UI.Btn(g, 690, 54, 146, 34, "Обновить", () => PgoPage.Update(), "io", Th.c.bg, "reload")
        S.pg.Push(this.upd)

        sf := g.Add("Text", "x220 y96 w422 h38 +0xE +0x100", "")
        this.sf := sf
        UI.ToBack(sf)
        sf.OnEvent("Click", (*) => PgoPage.SearchClick())
        sf.OnEvent("DoubleClick", (*) => PgoPage.SearchClick())
        UI.Font_(g, "s11 norm")
        q := g.Add("Edit", Format("x{} y96 w332 r1 Background{} c{} -E0x200 -Border", 264, UI.FIELD, Th.s.hi), "")
        ControlGetPos(, &fy, , &fh, sf.Hwnd)
        ControlGetPos(&ex, , &ew, , q.Hwnd)
        eh := UI.TextH(q) + 2
        DllCall("SetWindowPos", "Ptr", q.Hwnd, "Ptr", 0, "Int", ex, "Int", fy + (fh - eh) // 2, "Int", ew, "Int", eh, "UInt", 0x14)
        SendMessage(0x1501, 1, StrPtr("Название или номер…"), q)
        q.OnEvent("Change", (*) => PgoPage.Later())
        q.OnEvent("Focus", (*) => (PgoPage.qFocus := true, PgoPage.SearchDraw()))
        q.OnEvent("LoseFocus", (*) => (PgoPage.qFocus := false, PgoPage.SearchDraw()))
        UI.ToFront(q)
        q.searchFrame := sf.Hwnd
        this.q := q
        S.pg.Push(sf, q)

        this.gSeg := UI.Seg(g, 650, 96, 140, 38, ["Мужская", "Женская"], this.g = "f" ? 2 : 1, Th.c.bg)
        this.filterBtn := UI.Btn(g, 798, 96, 38, 38, "", () => PgoPage.ToggleFilters(), "io", Th.c.bg, "filters")
        S.pg.Push(this.gSeg, this.filterBtn)
        S.WatchChoice(this.gSeg, (*) => PgoPage.SegChanged())

        cv := g.Add("Text", "x220 y142 w616 h424 +0xE +0x100 +0x04000000", "")
        cv.OnEvent("Click", (*) => PgoPage.Click())
        cv.OnEvent("DoubleClick", (*) => PgoPage.Click())
        this.cv := cv
        Hover.Add(cv, (hot) => PgoPage.HoverOn(hot), true)
        S.pg.Push(cv)
        this.Status()
        this.Refilter()
    }

    static ToggleFilters() {
        if this.filterMenu {
            this.CloseFilters()
            return
        }
        g := Gui("-Caption +Border +ToolWindow +E0x08000000 +Owner" Settings.g.Hwnd)
        g.BackColor := UI.SIDEBG
        g.MarginX := 0, g.MarginY := 0
        UI.Label(g, 14, 10, 248, 30, "Ношение в госструктурах", Th.s.txt, "s10 bold", Th.s.side, false)
        UI.Btn(g, 286, 10, 110, 30, "Сбросить", () => PgoPage.ResetFilters(), "o", Th.c.side)
        this.sSeg := UI.Seg(g, 14, 48, 382, 32, ["Все", "Можно", "Нельзя"], this.state, Th.c.side)
        Settings.WatchChoice(this.sSeg, (*) => PgoPage.SetFilters(UI.SegGet(PgoPage.sSeg), PgoPage.cat))
        this.chips := g.Add("Text", "x14 y90 w382 h83 +0xE +0x100", "")
        Settings.WatchChoice(this.chips, (*) => PgoPage.ChipClick())
        Hover.Group(this.chips, () => PgoPage.ChipAt(), () => PgoPage.ChipsDraw())
        this.filterMenu := g
        this.ChipsDraw()
        this.UpdateFilterButton()
        if !this.chipSt {
            this.CloseFilters()
            return
        }
        ControlGetPos(&bx, &by, &bw, &bh, this.filterBtn.Hwnd)
        pt := Buffer(8)
        NumPut("Int", bx + bw - Gfx.Px(410), "Int", by + bh + Gfx.Px(8), pt)
        DllCall("ClientToScreen", "Ptr", Settings.g.Hwnd, "Ptr", pt)
        UI.Frame(g)
        Motion.Open(g)
        g.Show("NA x" NumGet(pt, 0, "Int") " y" NumGet(pt, 4, "Int") " w410 h" (104 + this.chipSt.height))
        Hover.Start(g)
    }

    static CloseFilters() {
        if !this.filterMenu
            return
        g := this.filterMenu
        this.filterMenu := this.chips := this.sSeg := this.chipSt := 0
        Hover.Stop(g)
        Hover.RemoveGui(g)
        UI.Forget(g, false)
        Motion.Close(g)
        this.UpdateFilterButton()
    }

    static FilterMessage(w, l, msg, hwnd) {
        if !this.filterMenu
            return
        if msg != 0x6
            this.DismissOutside(hwnd)
        else if !(w & 0xFFFF) {
            ; WM_ACTIVATE supplies the next window in lParam. Both are part of the picker.
            owner := Settings.g.Hwnd, menu := this.filterMenu.Hwnd
            if (hwnd = owner || hwnd = menu) && l != owner && l != menu
                this.CloseFilters()
        }
    }

    static DismissOutside(hwnd) {
        if !this.filterMenu || hwnd = this.filterBtn.Hwnd || hwnd = this.filterMenu.Hwnd
            return false
        if DllCall("IsChild", "Ptr", this.filterMenu.Hwnd, "Ptr", hwnd)
            return false
        this.CloseFilters()
        return hwnd = this.cv.Hwnd
    }

    static ResetFilters() {
        UI.SegSet(this.sSeg, 1)
        this.SetFilters(1, "")
    }

    static SetFilters(state, cat) {
        if this.state = state && this.cat = cat
            return
        this.state := state, this.cat := cat
        this.UpdateFilterButton()
        this.Refilter(true)
    }

    static UpdateFilterButton() {
        active := this.filterMenu || this.cat != "" || this.state != 1
        UI.BtnSet(this.filterBtn, "", "filters", active ? "p" : "io")
    }

    static OnShow() {
        Pgo.Ensure()
        this.UpdateFilterButton()
        if !Pgo.items.Length && !Pgo.busy
            Pgo.Sync()
        this.Status()
    }

    static Visible() => Settings.g && Settings.cur = "pgo" && this.cv

    static Status() {
        if !this.sub
            return
        try {
            this.sub.Text := Pgo.busy && !Pgo.Count() ? "" : (Pgo.status != "" ? Pgo.status : Pgo.Saved())
            UI.BtnSet(this.upd, Pgo.busy ? "Загрузка…" : "Обновить", "reload")
        }
    }

    static ToggleAuto() {
        enabled := UI.TogGet(this.autoToggle) ? 1 : 0
        if enabled = Pgo.autoUpdate
            return
        if !SaveOption(enabled, "Pgo", "AutoUpdate", "автообновление каталога") {
            UI.TogSet(this.autoToggle, Pgo.autoUpdate)
            return
        }
        Pgo.autoUpdate := enabled
        this.Status()
        if Pgo.autoUpdate
            Pgo.AutoSync()
        else
            SetTimer(Pgo.timer, 0)
    }

    static Update() {
        if Pgo.busy
            return Toast("Каталог уже обновляется")
        PgoImg.failed.Clear()
        Pgo.Sync()
    }

    static Later() {
        if !this.fT
            this.fT := () => PgoPage.Refilter()
        SetTimer(this.fT, -170)
    }

    static SegChanged() {
        ng := UI.SegGet(this.gSeg) = 2 ? "f" : "m"
        if ng = this.g
            return
        this.g := ng
        this.Refilter(true)
    }

    static Refilter(filterOnly := false) {
        if !this.cv
            return
        oldCount := this.list.Length
        words := []
        for w in StrSplit(Pgo.Low(Trim(this.q.Value)), " ", "`t") {
            if w != ""
                words.Push(w)
        }
        this.list := [], this.counts := Map(), all := 0
        for it in Pgo.items {
            if it.g != this.g
                continue
            preview := 0, allowed := 0
            for k, x in it.x {
                allowed += x[3] ? 1 : 0
                if preview && it.x[preview][3]
                    continue
                matches := true
                for w in words {
                    if !InStr(x[5], w) && !InStr(it.d, w) {
                        matches := false
                        break
                    }
                }
                if matches && (!preview || x[3])
                    preview := k
            }
            if !preview || (this.state = 2 && !allowed) || (this.state = 3 && allowed)
                continue
            this.counts[it.t] := this.counts.Get(it.t, 0) + 1
            all++
            if this.cat = "" || it.t = this.cat
                this.list.Push([it, preview, allowed])
        }
        this.counts[""] := all
        this.off := 0, this.hot := 0
        if !filterOnly || (oldCount != this.list.Length && this.q.Value = "")
            this.SearchDraw()
        if this.filterMenu
            this.ChipsDraw()
        this.Draw()
    }

    ; ── поиск ──
    static SearchDraw() {
        if !this.sf
            return
        this.sf.GetPos(, , &pw, &ph)
        st := {focus: this.qFocus, count: this.list.Length, text: this.q.Value, alt: ""}
        Gfx.SetImage(this.sf, Gfx.SearchBitmap(pw, ph, st))
        FitSearchEdit(this.sf, this.q, st)
        this.q.Redraw()
    }

    static SearchClick() {
        p := UI.CursorIn(this.sf)
        ControlGetPos(, , &pw, , this.sf.Hwnd)
        if this.q.Value != "" && p[1] >= pw - 46 * (A_ScreenDPI / 96) {
            this.q.Value := ""
            this.Refilter()
        }
        this.q.Focus()
    }

    static ChipsDraw() {
        if !this.filterMenu
            return
        this.chips.GetPos(, , &pw, &ph)
        st := {sel: this.cat, hot: Hover.Index(this.chips), counts: this.counts, rects: []}
        paint := (cx) => PgoPage.PaintChips(cx, st)
        hb := Gfx.Render(pw, ph, paint, Th.c.side)
        if !hb
            return
        ; Подстраиваем сетку, если категории перенеслись на дополнительную строку.
        if st.height != ph {
            DllCall("DeleteObject", "Ptr", hb)
            this.chips.Move(, , , st.height)
            if DllCall("IsWindowVisible", "Ptr", this.filterMenu.Hwnd)
                this.filterMenu.Show("NA w410 h" (104 + st.height))
            st.rects := []
            hb := Gfx.Render(pw, st.height, paint, Th.c.side)
        }
        Gfx.SetImage(this.chips, hb)
        this.chipSt := st
    }

    static PaintChips(cx, st) {
        s := cx.s, gr := cx.gr
        fnt := Gfx.F(cx, 11), h := 24 * s
        x := 0, y := 0
        for i, c in Pgo.CATS {
            n := String(st.counts.Get(c[1], 0))
            lw := Gfx.TextSize(gr, fnt, c[2])[1], nw := Gfx.TextSize(gr, fnt, n)[1]
            cw := lw + nw + 26 * s
            if x + cw > cx.w && x > 0
                x := 0, y += h + 5 * s
            on := (c[1] = st.sel)
            Gfx.FillRR(gr, x, y, cw, h, h / 2, i = st.hot ? (on ? Th.c.hoverSelected : Th.c.hoverFill) : (on ? Th.c.sel : Th.c.side))
            Gfx.StrokeRR(gr, x + 0.5, y + 0.5, cw - 1, h - 1, h / 2, on ? Th.c.acc : Th.c.line, 1)
            Gfx.TextAtY(gr, fnt, c[2], x + 11 * s, y, h, on ? Th.c.hi : Th.c.txt2)
            Gfx.TextAtY(gr, fnt, n, x + 11 * s + lw + 5 * s, y, h, on ? Th.c.accL : Th.c.dim2)
            st.rects.Push([x, y, cw, h])
            x += cw + 5 * s
        }
        st.height := Round(y / s) + 25
    }

    static ChipAt() {
        if !this.chipSt
            return 0
        p := UI.CursorIn(this.chips)
        for i, r in this.chipSt.rects {
            if p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]
                return i
        }
        return 0
    }

    static ChipClick() {
        i := this.ChipAt()
        if !i || this.cat = Pgo.CATS[i][1]
            return
        this.SetFilters(this.state, Pgo.CATS[i][1])
    }

    ; ── сетка карточек ──
    static Geo(w, s) {
        gap := 10 * s, cols := 4
        cw := (w - 10 * s - gap * (cols - 1)) / cols
        return {gap: gap, cols: cols, cw: cw, ch: 186 * s}
    }

    static MaxOff() {
        if !this.cv
            return 0
        this.cv.GetPos(, , &pw, &ph)
        s := A_ScreenDPI / 96
        g := this.Geo(Gfx.Px(pw), s)
        rows := Ceil(this.list.Length / g.cols)
        return Max(0, rows * (g.ch + g.gap) - g.gap - Gfx.Px(ph))
    }

    static Draw() {
        if !this.Visible() || !Settings.CanPaint()
            return
        this.cv.GetPos(, , &pw, &ph)
        this.off := Min(Max(this.off, 0), this.MaxOff())
        loading := Pgo.busy && !Pgo.Count()
        st := {list: this.list, off: this.off, hot: this.hot, rects: [], loading: loading}
        hb := Gfx.Render(pw, ph, (cx) => PgoPage.PaintGrid(cx, st))
        this.gridSt := st
        Gfx.SetImage(this.cv, hb)
        SetTimer(this.frame, loading ? -50 : 0)
    }

    static frame := () => PgoPage.Draw()

    static Pause() {
        this.CloseFilters()
        SetTimer(this.frame, 0)
        SetTimer(PgoDlg.frame, 0)
        if PgoImg.redraw
            SetTimer(PgoImg.redraw, 0)
        PgoImg.queue.Length := 0
    }

    static PaintGrid(cx, st) {
        s := cx.s, gr := cx.gr
        if !st.loading && !st.list.Length {
            msg := !Pgo.items.Length ? "Каталог ещё не загружен - нажми «Обновить»" : "Ничего не нашлось. Попробуй другое слово или сними фильтр"
            card := cx.Clone(), card.h -= Round(10 * s)
            Gfx.CardBase(card)
            Gfx.TextIn(gr, cx.fm, msg, 0, 0, cx.w, card.h, Th.c.dim2)
            return
        }
        g := this.Geo(cx.w, s)
        first := Floor(st.off / (g.ch + g.gap)) * g.cols + 1
        phase := A_TickCount / 280
        fb := Gfx.F(cx, 12, true), fm := Gfx.F(cx, 10), ft := Gfx.F(cx, 10, true)
        i := first
        while st.loading || i <= st.list.Length {
            row := (i - 1) // g.cols, col := Mod(i - 1, g.cols)
            x := col * (g.cw + g.gap), y := row * (g.ch + g.gap) - st.off
            if y > cx.h
                break
            hot := !st.loading && i = st.hot
            Gfx.FillRR(gr, x, y, g.cw, g.ch, 12 * s, hot ? Th.c.field : Th.c.card)
            Gfx.StrokeRR(gr, x + 0.5, y + 0.5, g.cw - 1, g.ch - 1, 12 * s, hot ? Th.c.acc : Th.c.line, 1)
            ih := 110 * s
            if st.loading {
                pulse := 0.11 + 0.045 * Sin(phase - col * 0.8 - row * 0.5)
                shade := 0xFF000000 | Th.Mix(Th.c.card, Th.c.txt, pulse)
                Gfx.FillRR(gr, x + 6*s, y + 6*s, g.cw - 12*s, ih, 9*s, shade)
                Gfx.FillRR(gr, x + 10*s, y + 125*s, g.cw * (0.78 - Mod(i, 3)*0.08), 10*s, 5*s, shade)
                Gfx.FillRR(gr, x + 10*s, y + 143*s, g.cw * 0.46, 7*s, 3*s, shade)
                Gfx.FillRR(gr, x + 10*s, y + 158*s, g.cw * 0.59, 18*s, 9*s, shade)
                i++
                continue
            }
            it := st.list[i][1], k := st.list[i][2], tx := it.x[k]
            Gfx.FillRR(gr, x + 6 * s, y + 6 * s, g.cw - 12 * s, ih, 9 * s, 0xFF1B1B1F)
            previous := A_IsCritical
            Critical()
            try {
                bm := PgoImg.Get(tx[2], 200)
                if bm
                    PgoImg.Draw(gr, bm, x + 8 * s, y + 8 * s, g.cw - 16 * s, ih - 4 * s)
            } finally Critical(previous)
            if !bm
                Gfx.Icon(gr, "clothes", x + g.cw / 2 - 14 * s, y + 6 * s + ih / 2 - 14 * s, 28 * s, 0xFF4A4A52, 0xFF1B1B1F, 1.6)
            if it.n {
                lw := Gfx.TextSize(gr, ft, "Новое")[1] + 14 * s
                Gfx.FillRR(gr, x + 12 * s, y + 12 * s, lw, 18 * s, 9 * s, Th.c.acc)
                Gfx.TextIn(gr, ft, "Новое", x + 12 * s, y + 12 * s, lw, 18 * s, Th.c.onacc)
            }
            Gfx.TextAtY(gr, fb, Gfx.Fit(gr, fb, tx[1] = "" ? "Без названия" : tx[1], g.cw - 20 * s), x + 10 * s, y + ih + 10 * s, 20 * s, Th.c.hi)
            meta := Pgo.CatName(it.t) " · № " it.d
            Gfx.TextAtY(gr, fm, Gfx.Fit(gr, fm, meta, g.cw - 20 * s), x + 10 * s, y + ih + 30 * s, 18 * s, Th.c.dim)
            allowed := st.list[i][3]
            col := allowed ? 0xFF3FB950 : 0xFFE5484D
            lab := allowed ? "Можно " allowed " из " it.x.Length : "Нельзя"
            bw := Gfx.TextSize(gr, ft, lab)[1] + 34 * s
            by := y + g.ch - 30 * s
            Gfx.FillRR(gr, x + 10 * s, by, bw, 20 * s, 10 * s, (col & 0xFFFFFF) | 0x30000000)
            Gfx.Icon(gr, allowed ? "check" : "close", x + 17 * s, by + 4 * s, 12 * s, col, Th.c.card, 2.4)
            Gfx.TextAtY(gr, ft, lab, x + 33 * s, by, 20 * s, col)
            st.rects.Push([i, x, y, g.cw, g.ch])
            i++
        }
        rows := Ceil(st.list.Length / g.cols), total := rows * (g.ch + g.gap) - g.gap
        Gfx.DrawListBar(cx, st.off, total, 4, 5)
    }

    static At() {
        if !this.gridSt
            return 0
        p := UI.CursorIn(this.cv)
        for r in this.gridSt.rects {
            if p[1] >= r[2] && p[1] < r[2] + r[4] && p[2] >= r[3] && p[2] < r[3] + r[5]
                return r[1]
        }
        return 0
    }

    static HoverOn(hot) {
        i := hot ? this.At() : 0
        if i != this.hot {
            this.hot := i
            this.Draw()
        }
    }

    static Click() {
        i := this.At()
        if i && this.list.Has(i)
            PgoDlg.Open(this.list[i][1], this.list[i][2])
    }

    static OnWheel(steps) {
        MouseGetPos(, , , &ctl, 2)
        if !this.cv || ctl != this.cv.Hwnd
            return
        if UI.ScrollBy(this, "off", steps, 110, this.MaxOff()) {
            this.hot := 0
            this.Draw()
        }
        return 0
    }
}

; ── карточка вещи: большое фото и все цвета ──
class PgoDlg {
    static frame := () => PgoDlg.DrawPhotos()
    static g := 0, it := 0, k := 1, big := 0, tex := 0, title := 0, info := 0, texSt := 0, texOff := 0

    static Open(it, k) {
        this.Close()
        this.it := it, this.k := k
        this.texOff := Max(0, k * 88 - 8 - 668) * A_ScreenDPI / 96
        owner := Settings.g
        g := Gui("-Caption +Border +Owner" owner.Hwnd)
        g.BackColor := UI.BG
        g.MarginX := 0, g.MarginY := 0
        this.g := g
        W := 720, H := 560
        card := g.Add("Text", Format("x12 y12 w{} h{} +0xE", W - 24, H - 24), "")
        Gfx.SetImage(card, Gfx.CardBitmap(W - 24, H - 24, "", ""))
        UI.ToBack(card)
        badge := g.Add("Text", "x26 y26 w40 h40 +0xE", "")
        Gfx.SetImage(badge, Gfx.DialogBadgeBitmap(40, 40, "clothes"))
        this.title := UI.Label(g, 78, 28, 560, 36, "", Th.s.hi, "s14 bold", Th.s.card)
        UI.Btn(g, W - 54, 28, 28, 28, "", () => PgoDlg.Close(), "ghost", Th.c.card, "close")
        this.big := g.Add("Text", "x26 y78 w330 h330 +0xE", "")
        this.info := g.Add("Text", "x372 y78 w322 h270 +0xE", "")
        UI.Btn(g, 372, 360, 322, 40, "Открыть на вики", () => Run(Pgo.WikiUrl(PgoDlg.it, PgoDlg.k)), "p", Th.c.card, "search")
        UI.Label(g, 26, 420, 668, 22, "Все цвета — нажмите для просмотра", Th.s.dim, "s9 bold", Th.s.card)
        tx := g.Add("Text", "x26 y446 w668 h88 +0xE +0x100", "")
        tx.OnEvent("Click", (*) => PgoDlg.TexClick())
        tx.OnEvent("DoubleClick", (*) => PgoDlg.TexClick())
        this.tex := tx
        UI.ApplyZ(g)
        UI.ShowDialog(this, W, H)
        this.Draw()
    }

    static Close() {
        if !this.g
            return
        g := this.g
        this.g := 0
        SetTimer(this.frame, 0)
        UI.CloseDialog(g)
    }

    static Draw() {
        if !this.g
            return
        it := this.it, x := it.x[this.k]
        this.title.Text := x[1] = "" ? "Без названия" : x[1]
        this.info.GetPos(, , &iw, &ih)
        Gfx.SetImage(this.info, Gfx.Render(iw, ih, (cx) => PgoDlg.PaintInfo(cx), Th.c.card))
        this.DrawPhotos()
    }

    static DrawPhotos() {
        if !this.g || !Settings.CanPaint()
            return
        st := {rects: [], loading: false, phase: A_TickCount / 280}
        this.big.GetPos(, , &bw, &bh)
        Gfx.SetImage(this.big, Gfx.Render(bw, bh, (cx) => PgoDlg.PaintBig(cx, st), Th.c.card))
        this.tex.GetPos(, , &tw, &tH2)
        Gfx.SetImage(this.tex, Gfx.Render(tw, tH2, (cx) => PgoDlg.PaintTex(cx, st), Th.c.card))
        this.texSt := st
        SetTimer(this.frame, st.loading ? -50 : 0)
    }

    static PhotoShade(st, file, large, offset := 0) {
        if file = "" || (PgoImg.failed.Get(file "|200", 0) >= 2 && (!large || PgoImg.failed.Get(file "|420", 0) >= 2))
            return Th.c.field
        st.loading := true
        return 0xFF000000 | Th.Mix(Th.c.card, Th.c.txt, 0.11 + 0.045 * Sin(st.phase - offset))
    }

    static PaintBig(cx, st) {
        s := cx.s, gr := cx.gr
        file := this.it.x[this.k][2]
        previous := A_IsCritical
        Critical()
        try {
            bm := PgoImg.Get(file, 420)
            if !bm
                bm := PgoImg.Get(file, 200)
            bg := bm ? 0xFF1B1B1F : this.PhotoShade(st, file, true)
            Gfx.FillRR(gr, 0, 0, cx.w, cx.h, 14 * s, bg)
            if bm
                PgoImg.Draw(gr, bm, 10 * s, 10 * s, cx.w - 20 * s, cx.h - 20 * s)
        } finally Critical(previous)
    }

    static PaintInfo(cx) {
        s := cx.s, gr := cx.gr
        it := this.it, x := it.x[this.k]
        col := x[3] ? 0xFF3FB950 : 0xFFE5484D
        Gfx.FillRR(gr, 0, 0, cx.w, 64 * s, 12 * s, (col & 0xFFFFFF) | 0x26000000)
        Gfx.StrokeRR(gr, 0.5, 0.5, cx.w - 1, 64 * s - 1, 12 * s, (col & 0xFFFFFF) | 0x99000000, 1)
        Gfx.Icon(gr, x[3] ? "check" : "close", 16 * s, 11 * s, 20 * s, col, Th.c.card, 2.4)
        Gfx.TextAtY(gr, Gfx.F(cx, 17, true), x[3] ? "Можно носить" : "Нельзя носить", 44 * s, 6 * s, 30 * s, col)
        Gfx.TextAtY(gr, Gfx.F(cx, 12), "сотрудникам государственных структур", 18 * s, 32 * s, 24 * s, Th.c.txt2)
        ok := 0
        for t in it.x
            ok += t[3] ? 1 : 0
        rows := [["Категория", Pgo.CatName(it.t)], ["Номер вещи", it.d], ["Одежда", it.g = "m" ? "мужская" : "женская"]
            , ["Цвет", this.k " из " it.x.Length], ["Разрешено цветов", ok " из " it.x.Length]]
        y := 84 * s
        fl := Gfx.F(cx, 13), fv := Gfx.F(cx, 13, true)
        for r in rows {
            Gfx.TextAtY(gr, fl, r[1], 4 * s, y, 28 * s, Th.c.dim)
            Gfx.TextRY(gr, fv, r[2], cx.w - 4 * s, y, 28 * s, Th.c.txt)
            Gfx.Rect(gr, 4 * s, y + 31 * s, cx.w - 8 * s, 1 * s, Th.c.line)
            y += 36 * s
        }
    }

    static PaintTex(cx, st) {
        s := cx.s, gr := cx.gr
        d := 80 * s, gap := 8 * s
        per := Max(1, Floor((cx.w + gap) / (d + gap)))
        x0 := -this.texOff
        for j, t in this.it.x {
            x := x0 + (j - 1) * (d + gap)
            if x + d < 0 || x > cx.w
                continue
            on := (j = this.k)
            previous := A_IsCritical
            Critical()
            try {
                bm := PgoImg.Get(t[2], 200)
                bg := bm ? 0xFF1B1B1F : this.PhotoShade(st, t[2], false, (j - 1) * 0.8)
                Gfx.FillRR(gr, x, 0, d, d, 10 * s, bg)
                if bm
                    PgoImg.Draw(gr, bm, x + 4 * s, 4 * s, d - 8 * s, d - 8 * s)
            } finally Critical(previous)
            Gfx.StrokeRR(gr, x + 1, 1, d - 2, d - 2, 10 * s, on ? Th.c.acc : Th.c.line2, on ? 2.5 * s : 1)
            col := t[3] ? 0xFF3FB950 : 0xFFE5484D
            Gfx.FillEllipse(gr, x + d - 22 * s, 4 * s, 18 * s, col)
            Gfx.Icon(gr, t[3] ? "check" : "close", x + d - 19 * s, 7 * s, 12 * s, 0xFFFFFFFF, col, 2.6)
            st.rects.Push([j, x, 0, d, d])
        }
        total := this.it.x.Length * (d + gap) - gap
        if total > cx.w
            Gfx.TextRY(gr, Gfx.F(cx, 10), "колёсико - ещё цвета", cx.w, d + 2 * s, cx.h - d - 2 * s, Th.c.dim2)
    }

    static TexClick() {
        if !this.texSt
            return
        p := UI.CursorIn(this.tex)
        for r in this.texSt.rects {
            if p[1] >= r[2] && p[1] < r[2] + r[4] && p[2] >= r[3] && p[2] < r[3] + r[5] {
                this.k := r[1]
                this.Draw()
                return
            }
        }
    }

    static OnWheel(steps) {
        if !this.g
            return
        MouseGetPos(, , , &ctl, 2)
        if ctl != this.tex.Hwnd
            return 0
        this.tex.GetPos(, , &tw)
        s := A_ScreenDPI / 96
        total := this.it.x.Length * 88 * s - 8 * s
        limit := Max(0, total - Gfx.Px(tw))
        if UI.ScrollBy(this, "texOff", steps, 88, limit)
            this.Draw()
        return 0
    }
}

HS("Телепорты", ".авиан", "/ctp 3024 -4558 15")
HS("Телепорты", ".ам", "/ctp -1895.23 2027.19 141")
HS("Телепорты", ".аод", "/ctp 1995.99 3062.44 47.06")
HS("Телепорты", ".аш", "/ctp -910 -2042 10")
HS("Телепорты", ".ашан", "/ctp 2732 3483 74")
HS("Телепорты", ".багама", "/ctp -1391.30 -585.35 30")
HS("Телепорты", ".балас", "/ctp -70.06 -1824.64 26.94")
HS("Телепорты", ".банк", "/ctp 315 -277 54")
HS("Телепорты", ".бк", "/ctp 500.44 109.79 96.49")
HS("Телепорты", ".бладс", "/ctp 496 -1330 29.40")
HS("Телепорты", ".бункер", "/ctp 2147.91, 2921.0, -61.9")
HS("Телепорты", ".бункеро", "/ctp 899.5518 -3246.038 -98.04907")
HS("Телепорты", ".ваг", "/ctp 967 -1817 31")
HS("Телепорты", ".ванила", "/ctp 131.33 -1302.93 29.23")
HS("Телепорты", ".визл", "/ctp -593 -929 24")
HS("Телепорты", ".гаражгг", "/ctp 405.9228, -954.1149, -99.6627")
HS("Телепорты", ".гг", "/ctp -292 -1930 30.138")
HS("Телепорты", ".гов", "/ctp -534.70 -222.07 37.60")
HS("Телепорты", ".емска", "/ctp 275.446, -1361.11, 24.5378")
HS("Телепорты", ".бол", "/ctp 1184 -1548 41")
HS("Телепорты", ".инт1", "/ctp -146.93 -595.68 166.43")
HS("Телепорты", ".инт10", "/ctp 2479.61 -272.62 -58.64")
HS("Телепорты", ".инт11", "/ctp 2521.91 -269.01 -39.73")
HS("Телепорты", ".инт12", "/ctp 2491.74 -246.01 -55.73")
HS("Телепорты", ".инт13", "/ctp 2154.34 2916.8 -84.9")
HS("Телепорты", ".инт14", "/ctp -1506.631 -2995.622 -82.207")
HS("Телепорты", ".инт16", "/ctp 561.89 -446.65 -69.65")
HS("Телепорты", ".инт4", "/ctp 2521 -234 -71")
HS("Телепорты", ".инт5", "/ctp 2540 -269 -59")
HS("Телепорты", ".инт6", "/ctp 303 -995 -94")
HS("Телепорты", ".инт7", "/ctp 227 -986 -99")
HS("Телепорты", ".инт8", "/ctp -3000 70 12")
HS("Телепорты", ".инт9", "/ctp 2532.13 -277.68 -65.33")
HS("Телепорты", ".ириш", "/ctp -3022 105 11.30")
HS("Телепорты", ".каз", "/ctp 923.161 47.937 81.106")
HS("Телепорты", ".кайо", "/ctp 4488.58 -4493.52 4")
HS("Телепорты", ".касатка", "/ctp 514.33, 4886.18, -62.59")
HS("Телепорты", ".лкн", "/ctp 1385 1154 114.40")
HS("Телепорты", ".лост", "/ctp 969.84 -128.40 74.40")
HS("Телепорты", ".лспд", "/ctp 429 -980 30.50")
HS("Телепорты", ".мара", "/ctp 991.3318 -2541.4946 28.2858")
HS("Телепорты", ".маркет", "/ctp -2353 295 170")
HS("Телепорты", ".мейз", "/ctp -75 -818 326")
HS("Телепорты", ".мекс", "/ctp 381.03 23.12 91.40")
HS("Телепорты", ".мол", "/ctp 61.67 -1751.80 47")
HS("Телепорты", ".мэр", "/ctp -534.70 -222.07 37.60")
HS("Телепорты", ".особняк", "/ctp 5011.070 -5750.629 32.853")
HS("Телепорты", ".офис", "/ctp -60 -787 44")
HS("Телепорты", ".офис2", "/ctp -106 -612 36")
HS("Телепорты", ".офис3", "/ctp -1589 -545 35")
HS("Телепорты", ".офис4", "/ctp -1378 -508 33")
HS("Телепорты", ".палето", "/ctp -229.238 6108.973 75.349")
HS("Телепорты", ".пд", "/ctp 429 -980 30.50")
HS("Телепорты", ".ричман", "/ctp -1927.219 358.418 103.399")
HS("Телепорты", ".рм", "/ctp -1526 858 181")
HS("Телепорты", ".рокфорд", "/ctp -78.035 995.733 247.247")
HS("Телепорты", ".рынок", "/ctp -1245 -1472 4")
HS("Телепорты", ".сбалас", "/ctp -75.705 -1811.187 26.942")
HS("Телепорты", ".сбладс", "/ctp 510 -1377 24")
HS("Телепорты", ".сваг", "/ctp 961 -1856 24")
HS("Телепорты", ".свн", "/ctp -594.387 -929.585 32.525")
HS("Телепорты", ".сгов", "/ctp -533 -176 43")
HS("Телепорты", ".сдпб", "/ctp -452 5999 27")
HS("Телепорты", ".ссд", "/ctp 1870 3696 29")
HS("Телепорты", ".семс", "/ctp 1135 -1544 35")
HS("Телепорты", ".серв", "/ctp 2168.0, 2920.0, -84.0")
HS("Телепорты", ".сир", "/ctp -2956.760 42.077 7.964")
HS("Телепорты", ".скайо", "/ctp 4995 -5739 19")
HS("Телепорты", ".слкн", "/ctp 1397.579 1141.242 107.02")
HS("Телепорты", ".смара", "/ctp 1037 -2552 28")
HS("Телепорты", ".спд", "/ctp 463 -1006 30")
HS("Телепорты", ".срм", "/ctp -1512.286 841.529 177.000")
HS("Телепорты", ".сфз", "/ctp -2270 3284 30")
HS("Телепорты", ".сфиб", "/ctp 2527 -336 101")
HS("Телепорты", ".сфэм", "/ctp -237.851 -1508.816 32.935")
HS("Телепорты", ".сш", "/ctp 1888.585 3625.920 34.193")
HS("Телепорты", ".трас", "/ctp 7400 3946 1124")
HS("Телепорты", ".трасс", "/ctp 7400 -656 1124")
HS("Телепорты", ".фз", "/ctp -2336 3257 32.50")
HS("Телепорты", ".фиб", "/ctp 2527 -377 93")
HS("Телепорты", ".фэм", "/ctp -204.29 -1513.69 31.60")
HS("Телепорты", ".хум", "/ctp 3569.54 3789.48 30")
HS("Телепорты", ".чил", "/ctp 498 5592 795")
HS("Телепорты", ".шд", "/ctp -434.87 6024.54 31.50")
HS("Телепорты", ".шд2", "/ctp 1843.770 3666.384 33.760")
HS("Телепорты", ".як", "/ctp -1556.36 113.07 57")

HS("Команды", ".лид12", "/templeader 12")
HS("Команды", ".лид11", "/templeader 11")
HS("Команды", ".лид10", "/templeader 10")
HS("Команды", ".лид9", "/templeader 9")
HS("Команды", ".лид8", "/templeader 8")
HS("Команды", ".лид7", "/templeader 7")
HS("Команды", ".лид6", "/templeader 6")
HS("Команды", ".лид5", "/templeader 5")
HS("Команды", ".лид4", "/templeader 4")
HS("Команды", ".лид3", "/templeader 3")
HS("Команды", ".лид2", "/templeader 2")
HS("Команды", ".лид1", "/templeader 1")
HS("Команды", "/stl", "/settimelocal ")
HS("Команды", "/dv", "/delveh")
HS("Команды", "/vs", "/vehstat")
HS("Команды", "/auf", "/auncuff ")
HS("Команды", "/acf", "/acuff ")
HS("Команды", "/bc", "/bancheck ")
HS("Команды", "/jc", "/ajailcheck ")
HS("Команды", "/tf", "/tempfamily ")
HS("Команды", "/setmat", "/setmaterials ")
HS("Команды", "/sm", "/sendmark ")
HS("Команды", "/ajcomp", "/ajailcompens ")
HS("Команды", "/jc2", "/checkjailcompens ")
HS("Команды", "/inv", "/inventory ")
HS("Команды", "/lead", "/leaders")
HS("Команды", "/gt", "/get_buffs ")
HS("Команды", "/tn", "/tempname ")
HS("Команды", "/zzd", "/zzdebug")
HS("Команды", "/tgzone", "/togglegreenzone")
HS("Команды", "/mc", "/mutecheck ")
HS("Команды", "/ld", "/lastdriver ")
HS("Команды", "/sk", "/skick ")
HS("Команды", "/k", "/kick ")
HS("Команды", "/aui", "/auninvite ")
HS("Команды", "/aif", "/ainfect ")
HS("Команды", "/tl", "/templeader ")
HS("Команды", "/gc", "/getcar ")
HS("Команды", "/ad", "/admins{enter}")
HS("Команды", "/p", "/players")
HS("Команды", "/res", "/rescue ")
HS("Команды", "/sp", "/spec ")
HS("Команды", "/spo", "/specoff{Enter}{F5}")
HS("Команды", "/kill", "/hp  0{Left 2}")
HS("Команды", "/ch", "/chide")
HS("Команды", "/sd", "/setdim ")
HS("Команды", "/afk", "/a афк  мин{Left 4}")
HS("Команды", "/scd", "/setcardim ")
HS("Команды", "/rst", "/resettempname ")
HS("Команды", "/hard", "/hardban ")
HS("Команды", "/as", "/asms ")
HS("Команды", "/unb", "/unban ")
HS("Команды", "/unj", "/unjail ")
HS("Команды", "/dvr", "/delvehrange ")
HS("Команды", "/ob", "/objdl")
HS("Команды", "/tac", "/toggleachat")
HS("Команды", "/um", "/unmute ")
HS("Команды", "/aj", "/ajail ")
HS("Команды", "/rsd", "/rsetdim ")
HS("Команды", "/pt", "/pulltrunk ")
HS("Команды", "/sc", "/showcheats")
HS("Команды", "/ae", "/aeject ")
HS("Команды", "/wch", "/warncheck ")
HS("Команды", "/remsnow", "/removesnowman")
HS("Команды", "/gb", "/gunban ")
HS("Команды", "/gbch", "/gunbancheck ")
HS("Команды", "/kgg", "/kickgg ")
HS("Команды", "/startft", "/startfamtimer ")
HS("Команды", "/stopft", "/stopfamtimer ")
HS("Команды", "/conft", "/continuefamtimer ")
HS("Команды", "/delft", "/deletefamtimer ")
HS("Команды", "/listft", "/listfamtimers")
HS("Команды", "/clearft", "/clearallfamtimer")
HS("Команды", "/sl", "/speedlimit ")
HS("Команды", "/usl", "/unspeedlimit")
HS("Транслиты", "/gh", "/gh ")
HS("Транслиты", "/getcar", "/getcar ")
HS("Транслиты", "/mtp", "/mtp ")
HS("Транслиты", "/delveh", "/delveh ")
HS("Транслиты", "/a", "/a ")
HS("Транслиты", "/asms", "/asms ")
HS("Транслиты", "/dl", "/dl ")
HS("Транслиты", "/zzdebug", "/zzdebug ")
HS("Транслиты", "/gm", "/gm ")
HS("Транслиты", "/players", "/players ")
HS("Транслиты", "/gid", "/gid ")
HS("Транслиты", "/id", "/id ")
HS("Транслиты", "/admins", "/admins ")
HS("Транслиты", "/esp", "/esp ")
HS("Транслиты", "/tpcar", "/tpcar ")
HS("Транслиты", "/incar", "/incar ")
HS("Транслиты", "/tp", "/tp ")
HS("Транслиты", "/gtp", "/gtp ")
HS("Транслиты", "/rmtp", "/rmtp ")
HS("Транслиты", "/aveh", "/aveh ")
HS("Транслиты", "/kick", "/kick ")
HS("Транслиты", "/mute", "/mute ")
HS("Транслиты", "/unmute", "/unmute ")
HS("Транслиты", "/hp", "/hp ")
HS("Транслиты", "/chide", "/chide ")
HS("Транслиты", "/spec", "/spec ")
HS("Транслиты", "/specoff", "/specoff ")
HS("Транслиты", "/ajail", "/ajail ")
HS("Транслиты", "/tph", "/tph ")
HS("Транслиты", "/ctp", "/ctp ")
HS("Транслиты", "/setdim", "/setdim ")
HS("Транслиты", "/rsetdim", "/rsetdim ")
HS("Транслиты", "/rescue", "/rescue ")
HS("Транслиты", "/pulltrunk", "/pulltrunk ")
HS("Транслиты", "/rid", "/rid ")
HS("Транслиты", "/aeject", "/aeject ")
HS("Транслиты", "/lastdriver", "/lastdriver ")
HS("Транслиты", "/mutecheck", "/mutecheck ")
HS("Транслиты", "/ajailcheck", "/ajailcheck ")
HS("Транслиты", "/bancheck", "/bancheck ")
HS("Транслиты", "/warncheck", "/warncheck ")
HS("Транслиты", "/gunbancheck", "/gunbancheck ")
HS("Транслиты", "/gunban", "/gunban ")
HS("Транслиты", "/lastac", "/lastac ")
HS("Транслиты", "/startfamtimer", "/startfamtimer ")
HS("Транслиты", "/stopfamtimer", "/stopfamtimer ")
HS("Транслиты", "/continuefamtimer", "/continuefamtimer ")
HS("Транслиты", "/deletefamtimer", "/deletefamtimer ")
HS("Транслиты", "/listfamtimers", "/listfamtimers ")
HS("Транслиты", "/speedlimit", "/speedlimit ")
HS("Транслиты", "/unspeedlimit", "/unspeedlimit ")
HS("Транслиты", "/fuel", "/fuel ")
HS("Транслиты", "/rgh", "/rgh ")
HS("Транслиты", "/skin", "/skin ")
HS("Транслиты", "/resetskin", "/resetskin ")
HS("Транслиты", "/rresetskin", "/rresetskin ")
HS("Транслиты", "/rasms", "/rasms ")
HS("Транслиты", "/warn", "/warn ")
HS("Транслиты", "/unwarn", "/unwarn ")
HS("Транслиты", "/ban", "/ban ")
HS("Транслиты", "/hardban", "/hardban ")
HS("Транслиты", "/repair", "/repair ")
HS("Транслиты", "/rrepair", "/rrepair ")
HS("Транслиты", "/unjail", "/unjail ")
HS("Транслиты", "/rctp", "/rctp ")
HS("Транслиты", "/setcardim", "/setcardim ")
HS("Транслиты", "/rsetcardim", "/rsetcardim ")
HS("Транслиты", "/acuff", "/acuff ")
HS("Транслиты", "/auncuff", "/auncuff ")
HS("Транслиты", "/rauncuff", "/rauncuff ")
HS("Транслиты", "/unescort", "/unescort ")
HS("Транслиты", "/freeze", "/freeze ")
HS("Транслиты", "/rfreeze", "/rfreeze ")
HS("Транслиты", "/freezeveh", "/freezeveh ")
HS("Транслиты", "/ainfect", "/ainfect ")
HS("Транслиты", "/ungunban", "/ungunban ")
HS("Транслиты", "/marketplace", "/marketplace ")
HS("Транслиты", "/rgtp", "/rgtp ")
HS("Транслиты", "/veh", "/veh ")
HS("Транслиты", "/rveh", "/rveh ")
HS("Транслиты", "/excar", "/excar ")
HS("Транслиты", "/rskick", "/rskick ")
HS("Транслиты", "/templeader", "/templeader ")
HS("Транслиты", "/racuff", "/racuff ")
HS("Транслиты", "/givelic", "/givelic ")
HS("Транслиты", "/fixcar", "/fixcar ")
HS("Транслиты", "/rfreezeveh", "/rfreezeveh ")
HS("Транслиты", "/auninvite", "/auninvite ")
HS("Транслиты", "/afuninvite", "/afuninvite ")
HS("Транслиты", "/eventon", "/eventon ")
HS("Транслиты", "/eventoff", "/eventoff ")
HS("Транслиты", "/zone", "/zone ")
HS("Транслиты", "/nextzone", "/nextzone ")
HS("Транслиты", "/stopzone", "/stopzone ")
HS("Транслиты", "/feventon", "/feventon ")
HS("Транслиты", "/feventoff", "/feventoff ")
HS("Транслиты", "/fstatic", "/fstatic ")
HS("Транслиты", "/fkick", "/fkick ")
HS("Транслиты", "/tcircle", "/tcircle ")
HS("Транслиты", "/seteventtime", "/seteventtime ")
HS("Транслиты", "/reseteventtime", "/reseteventtime ")
HS("Транслиты", "/afterevent", "/afterevent ")
HS("Транслиты", "/delvehrange", "/delvehrange ")
HS("Транслиты", "/rskin", "/rskin ")
HS("Транслиты", "/alock", "/alock ")
HS("Транслиты", "/gw", "/gw ")
HS("Транслиты", "/unban", "/unban ")
HS("Транслиты", "/ajailcompens", "/ajailcompens ")
HS("Транслиты", "/rhp", "/rhp ")
HS("Транслиты", "/rarmour", "/rarmour ")
HS("Транслиты", "/tempfamily", "/tempfamily ")
HS("Транслиты", "/takelic", "/takelic ")
HS("Транслиты", "/tempname", "/tempname ")
HS("Транслиты", "/resettempname", "/resettempname ")
HS("Транслиты", "/aclearchat", "/aclearchat ")
HS("Транслиты", "/togglegreenzone", "/togglegreenzone ")
HS("Транслиты", "/resetpark", "/resetpark ")
HS("Транслиты", "/giveLawyerLic", "/giveLawyerLic ")
HS("Транслиты", "/takeLawyerLic", "/takeLawyerLic ")
HS("Транслиты", "/sendmark", "/sendmark ")
; HS("Команды", "/gs", "/gs")
; HS("Команды", "/cesp", "/cesp")
; HS("Команды", "/tpatm", "/tpatm")
; HS("Команды", "/mediaonline", "/mediaonline")
; HS("Команды", "/delobj", "/delobj")
; HS("Команды", "/yankton", "/yankton")
HS("Команды", "/rrskin", "/rresetskin ")
HS("Команды", "/unw", "/unwarn ")
HS("Команды", "/rscd", "/rsetcardim ")
HS("Команды", "/unesc", "/unescort ")
HS("Команды", "/fr", "/freeze ")
HS("Команды", "/rfr", "/rfreeze ")
HS("Команды", "/spwc", "/spawncars ")
HS("Команды", "/spfc", "/spawnfamcars ")
HS("Команды", "/frv", "/freezeveh ")
HS("Команды", "/fmat", "/fmaterials ")
HS("Команды", "/ungb", "/ungunban ")
HS("Команды", "/market", "/marketplace")
HS("Команды", "/racf", "/racuff ")
HS("Команды", "/glic", "/givelic ")
HS("Команды", "/fc", "/fixcar ")
HS("Команды", "/rfrv", "/rfreezeveh ")
HS("Команды", "/faui", "/afuninvite ")
HS("Команды", "/gtch", "/gettopcheaters")
HS("Команды", "/fk", "/fkick ")
HS("Команды", "/lac", "/lastac ")
HS("Команды", "/rsk", "/resetskin ")
HS("Команды", "/rep", "/repair ")
HS("Команды", "/rrep", "/rrepair ")
HS("Команды", "/rauf", "/rauncuff ")
HS("Команды", "/rskk", "/rskick ")
HS("Команды", "/eon", "/eventon ")
HS("Команды", "/eoff", "/eventoff ")
HS("Команды", "/nz", "/nextzone ")
HS("Команды", "/sz", "/stopzone ")
HS("Команды", "/feon", "/feventon ")
HS("Команды", "/feoff", "/feventoff ")
HS("Команды", "/fst", "/fstatic ")
HS("Команды", "/tc", "/tcircle ")
HS("Команды", "/setet", "/seteventtime ")
HS("Команды", "/ret", "/reseteventtime ")
HS("Команды", "/aft", "/afterevent ")
HS("Команды", "/rar", "/rarmour ")
HS("Команды", "/tlic", "/takelic ")
HS("Команды", "/acc", "/aclearchat ")
HS("Команды", "/rp", "/resetpark ")
HS("Команды", "/gll", "/giveLawyerLic ")
HS("Команды", "/tll", "/takeLawyerLic ")

HS("Ответы игрокам", ".ава", "Аватарку для профиля можно установить на сайте Majestic ID (https://id.majestic-rp.ru/), чтобы загрузить картинку, откройте личный кабинет и перейдите в раздел `"Настройки`".")
HS("Ответы игрокам", ".авто", "Чтобы эвакуировать Ваше авто, воспользуйтесь маркером Сервиса (Гаечный ключ на карте).")
HS("Ответы игрокам", ".ачивки", "Раз в неделю каждой фракции дается случайный набор из 6 заданий, за выполнение которых на склад или баланс фракции начисляется награда. Для отслеживания своего вклада в цель наведитесь на `"i`" в соответствующем меню.")
HS("Ответы игрокам", ".багвойс", "Если проблемы с войс-чатом не решаются после нескольких перезаходов, отключите все лишние аудиовходы и выходы через настройки звука, затем удалите аудиоустройство в Диспетчере устройств и перезагрузите ПК. Если не помогло, попробуйте изменить IP с помощью различных программ.")
HS("Ответы игрокам", ".багвойс2", "Для того чтобы войс-чат заработал, перезайдите в игру.")
HS("Ответы игрокам", ".батискаф", "Чтобы выполнить задание с батискафом, приезжайте в магазин водного транспорта и возьмите на тест-драйв батискаф Kraken Avisa.")
HS("Ответы игрокам", ".блок", "Все имущество, взятое со склада гос. фракции, а также из багажников государственных автомобилей, получает эффект, блокирующий какую-либо передачу имущества игрокам не из гос. структур, а также выбрасывание на пол или складывание в какой-либо склад, кроме фракционного. При увольнении предметы автоматически возвращаются на склад.")
HS("Ответы игрокам", ".блоккил", "При смерти гос. сотрудника игрок из крайм-фракции или семьи может подобрать предметы и распоряжаться ими, как и раньше.")
HS("Ответы игрокам", ".взакак", "Мероприятие Воздушный Груз происходит раз в 4 часа, начиная с 00:00. На карте появляется метка с двумя голубыми зонами. Из внешней голубой зоны можно телепортироваться на мероприятие (сменится дименшен). При телепортации есть возможность выбрать семью или фракцию, за которую вы будете участвовать.")
HS("Ответы игрокам", ".виз", "Это визуальный баг. Попробуйте перезайти на сервер.")
HS("Ответы игрокам", ".впад", "В магазине водного транспорта можно взять батискаф в тест-драйв и погрузиться (например, Kraken Avisa).")
HS("Ответы игрокам", ".гн", "Gnews принимаются лишь во время, кратное 10 минутам. К примеру, 15:30, 15:40.")
HS("Ответы игрокам", ".достразр", "F2 > Магазин > Главная. В `"Черный рынок`" откройте все позиции под знаком `"?`"")
HS("Ответы игрокам", ".егерь", "Сначала получите лицензию HUNTING в мэрии, затем устройтесь Охотником (F3 - Работа - Охотник). Возьмите заказ в планшете в приложении `"Охотник`", найдите животное в указанной зоне и разделайте его ножом (G - Разделать животное). Охотиться лучше охотничьим ружьём или арбалетом из магазина охоты: неподходящее оружие ухудшает качество добычи.")
HS("Ответы игрокам", ".зак", "Это регулируется IC законами. Изучить их можно в разделе `"Government`" на форуме: https://forum.majestic-rp.ru/.")
HS("Ответы игрокам", ".звук", "Я не слышу -> У игрока проблемы со слухом / либо его полное отсутствие. Я без звука -> У игрока проблемы с самим звуком /наушники /динамики.")
HS("Ответы игрокам", ".золруч", "Вам нужно найти кусты ягод, травы, водоросли или морепродукты. Когда вы будете рядом с точкой, которую можете собрать, у вас появится метка на миникарте. Для сбора вам нужен нож. Метки, которые вы можете лутать, можно найти на нашей Интерактивной карте.")
HS("Ответы игрокам", ".исч", "Все транспортные средства исчезают со временем, если с ними не взаимодействовать.")
HS("Ответы игрокам", ".клетки", "Клетки закрываются на 20 и 55 минуте каждого часа. Открываются через 5 минут.")
HS("Ответы игрокам", ".кодкр", "Вам нужно устроиться пожарным и выполнить 4 заказа. F3 - Работа - Пожарная часть.")
HS("Ответы игрокам", ".конв", "В меню вашей кухни ускорьте приготовление блюда - 2 раза. Ускорять блюдо можно каждый час.")
HS("Ответы игрокам", ".машин", "Гос.цены всех [IRL] машин Вы можете посмотреть тут - https://cutt.ly/wKJXjiO")
HS("Ответы игрокам", ".мясо", "Мясо, шкуры и трофеи с животных можно продавать мяснику на рынке, людям через маркетплейс или использовать для готовки (мясо).")
HS("Ответы игрокам", ".нагрдроп", "В Войне за воздушный груз, цехах, дилерах появились награды за индивидуальные заслуги. Предмет выбирается случайным образом и выдается сразу в инвентарь или склад маркетплейса. Список предметов и заслуг не раскрывается администрацией.")
HS("Ответы игрокам", ".невак", "К сожалению, мы не вакцинируем. Вы можете поискать врачей в больницах штата или воспользоваться экспериментальной пилюлей `"Имморталитикс`", купив её на маркетплейсе.")
HS("Ответы игрокам", ".низк", "У вас включен режим низкого качества. Вы можете отключить его в F2 - Настройки.")
HS("Ответы игрокам", ".ник", "Для смены ника или внешности откройте меню с помощью F2 > Магазин > Персонаж.")
HS("Ответы игрокам", ".нпсконт", "Вам нужно приехать во время спавна контрабанды и убить NPC.")
HS("Ответы игрокам", ".одежда", "Список разрешенной одежды для государственных сотрудников Вы можете посмотреть на официальном Wiki Majestic: https://wiki.majestic-rp.ru/ru/clothes/male?sortBy=isStateAllowed&sortValue=-1")
HS("Ответы игрокам", ".перед", "Вы передаете имущество на свой страх и риск.")
HS("Ответы игрокам", ".пикибаны", "За 3 минуты до начала капта можно начать пики и баны карт для капта. Для этого нужно выбрать соответствующий пункт на карте каптов на квадрате, за который будет сражение. Если семья не участвует в пиках и банах, выбор происходит случайным образом.")
HS("Ответы игрокам", ".плечо", "Чтобы поменять плечо стрельбы, зайдите в F2 - Настройки - Назначение клавиш - Смена ракурса при прицеливании. Там вы можете установить удобную для вас клавишу, чтобы менять плечо.")
HS("Ответы игрокам", ".послужн", "Вы можете купить на маркетплейсе. Можно приготовить. Чтобы приготовить испорченное блюдо, в книге рецептов нужно выбрать уже изученное блюдо, у которого низкий шанс приготовления, во время приготовления его не нужно ускорять, чтобы не повышать шанс удачного приготовления.")
HS("Ответы игрокам", ".поставка", "В 30 минут каждого часа, начиная с 00:30, на карте появляется до 4 меток скоплений контрабанды. Там появляются NPC с повышенным здоровьем. NPC нападают на всех, кто проявил агрессию или взаимодействует с ящиком. Из NPC также выпадает оружие или другие награды с некоторым шансом.")
HS("Ответы игрокам", ".поход", "Изменить походку и эмоции лица можно в F2 - Настройки - Главное - Стиль походки.")
HS("Ответы игрокам", ".прическ", "Список разрешенных причесок для государственных сотрудников Вы можете посмотреть на официальном Wiki Majestic: https://wiki.majestic-rp.ru/ru/haircuts/male")
HS("Ответы игрокам", ".пром", "Промокод можно ввести при регистрации персонажа или командой /promo. Промокод медиа дает 50.000$ и 7 дней Majestic Premium, промокод обычного игрока - 20.000$ и 3 дня Premium; деньги выдаются при достижении 3-го уровня персонажа.")
HS("Ответы игрокам", ".пузо", "Чтобы лечь на живот, откройте F2 - Позы - Лечь на живот.")
HS("Ответы игрокам", ".рел", "Полностью перезайдите на сервер через F1 - Отключиться.")
HS("Ответы игрокам", ".увол", "Для увольнения из фракции через функционал вам нужно иметь открытое улучшение в Majestic Premium, которое даётся за 5 дней активной подписки, после зайти в планшет - фракция, и у вас появится индикатор двери. Уволиться можно только не из силовых фракций.")
HS("Ответы игрокам", ".сам", "Чтобы покинуть не силовую фракцию с помощью Премиум, откройте планшет - выберите фракцию, а после нажмите в правом верхнем углу `"Покинуть фракцию`". Учтите, у Вас не должно быть выговоров.")
HS("Ответы игрокам", ".спб", "Если одно из отделений ЕМС сильно загружено, вы будете спавниться в другом, менее загруженном отделении.")
HS("Ответы игрокам", ".суд", "Снять судимость можно в `"Government`".")
HS("Ответы игрокам", ".схрон", "Раз в 4 часа начиная с 10:00 на карте появляются красные метки крупных скоплений ящиков. Локации открываются поэтапно с задержкой 5 минут в группе по 3 каждого типа ресурсов, начиная с южной части карты.")
HS("Ответы игрокам", ".тайм", "Это визуальный баг таймера, часы идут, и коины вам начислятся после того, как время истечет.")
HS("Ответы игрокам", ".тайники", "Тайники переименованы в `"Контрабанда`" и разделены на два типа: `"Поставка`" и `"Схрон`". Схрон - это то, что ранее называлось `"Опасные тайники`". Поставка - это новый вид мероприятия, в котором вы сражаетесь с NPC и другими игроками за содержимое ящиков. Одиночные тайники удалены.")
HS("Ответы игрокам", ".тухл", "Нужно испортить 1% качества еды у продукта или блюда. Для выполнения задания лучше использовать приготовленные блюда, они быстрее портятся. Чтобы задание выполнилось, нужно находиться в игре, и блюдо должно быть у вас в инвентаре.")
HS("Ответы игрокам", ".тюнмаркет", "На маркетплейсе есть возможность продавать следующие виды тюнинга: винилы, обвесы, номерные рамки, элементы тюнинга (например, новогодняя елочка на крыше) и диски. Предметы продаются исключительно из донат инвентаря и после покупки попадают туда же. Снимать тюнинг с авто для продажи невозможно.")
HS("Ответы игрокам", ".тюнмаркет2", "Любой тюнинг можно предпросмотреть находясь в здании Маркетплейса (F3 - Важное - Маркетплейс). Для этого нужно зайти в необходимый элемент тюнинга и выбрать нужный автомобиль.")
HS("Ответы игрокам", ".удофунк", "Силовым фракциям без удостоверения заблокирован функционал, связанный с задержанием, а также склад и гардероб. Удостоверение можно получить у бота-помощника в мэрии, а в армии (SANG) - у Марка Эспера недалеко от столовой в Форт-Занкудо.")
HS("Ответы игрокам", ".фам", "/c - IC чат, /cb - OOC чат.")
HS("Ответы игрокам", ".фрак", "/f - IC чат, /fb - OOC чат.")
HS("Ответы игрокам", ".фракзад", "Фракциям добавлены задания (F2 - Задания - Фракционные задания). За выполнение заданий начисляются звезды, за которые выдается награда. Прогресс заданий общий на аккаунт и сохраняется при выходе из фракции.")
HS("Ответы игрокам", ".чат", "Все настройки чата можно найти в F2 - Настройки - Игровой чат.")
HS("Ответы игрокам", ".черндень", "Для этого надо зайти в дом/квартиру, подойти к холодильнику и через `"Е`" положить туда продукты, у которых есть процент состояния. Можете купить самые дешевые на маркетплейсе или собрать самостоятельно (апельсины или грибы)")
HS("Репорты", ".да", "Здравствуйте. Да.{enter}")
HS("Репорты", ".дел", "Приветствую. Сделано.{enter}")
HS("Репорты", ".здр", "Здравствуйте.")
HS("Репорты", ".иду", "Приветствую, лечу к вам на помощь.{enter}")
HS("Репорты", ".краш", "Здравствуйте. Если у Вас есть доказательства краша, предоставьте их, пожалуйста, в репорт.{enter}")
HS("Репорты", ".непон", "Приветствую. Не понял сути Вашего вопроса.{enter}")
HS("Репорты", ".нет", "Здравствуйте. Нет.{enter}")
HS("Репорты", ".номер", "Приветствую, чтобы узнать список бизнесов для ограбления, позвоните по следующему номеру - 28121969.{enter}")
HS("Репорты", ".ож", "Здравствуйте. На сервере сейчас технические неполадки, ответ займет больше времени, чем обычно.{enter}")
HS("Репорты", ".опрабаг", "Приветствую, предоставьте видеозапись бага, и я Вам помогу.{enter}")
HS("Репорты", ".пир", "Здравствуйте, PR-ассистенты не отвечают на игровые тикеты. Задайте им вопросы в личные сообщения дискорда.{enter}")
HS("Репорты", ".текст", "Приветствую, опишите текстом.{enter}")
HS("Репорты", ".адм", "Напишите тому администратору, который наказал Вас. Если нужен его дискорд, напишите в репорт его ник.")
HS("Репорты", ".акт", "Ваша проблема актуальна?")
HS("Репорты", ".неактив", "Обращение неактивно больше минуты, вынужден его закрыть. Если вопрос остается нерешенным, создайте новое обращение и ждите ответа.")
HS("Репорты", ".амни", "Я выдал вам минимальное наказание, оно не подлежит амнистии.")
HS("Репорты", ".амнистия", "Амнистию может выдать только тот администратор, от которого вы получили наказание. Обратитесь к нему в репорте, написав именной репорт на его имя, или в Discord.")
HS("Репорты", ".накт", "Вы получили наказание по тикету. Если у вас есть вопросы, Вы можете проверить информацию в личном кабинете: https://id.majestic-rp.ru/support в разделе нашего сервера во вкладке `"Наказания`" или же связаться с администратором, который рассматривал тикет.")
HS("Репорты", ".анлак", "Наказать не смогу, не видел полной ситуации происходящего.")
HS("Репорты", ".баг", "Мы осведомлены о проблеме и передали её разработчикам. Приносим извинения за доставленные неудобства.")
HS("Репорты", ".багдс", "Передайте эту информацию в Сообщить-о-Баге, в Официальном Дискорд-канале Majestic.")
HS("Репорты", ".баги", "Не слышал ранее о таком, вероятно, это баг. Вы можете передать эту информацию в Сообщить-о-баге, в Официальном Дискорд-канале Majestic.")
HS("Репорты", ".багреп", "Если вы нашли баг, пожалуйста, оставьте баг-репорт в официальном дискорде проекта: Текстовые каналы - `"Сообщить о баге`". Ссылка на канал: https://discord.com/channels/530693013622489088/991471344644538480.")
HS("Репорты", ".бб", "Вы вышли с сервера, закрываю репорт.")
HS("Репорты", ".бенз", "Администрация не заправляет транспортные средства игроков.")
HS("Репорты", ".вод", "Администрация не извлекает автомобили из воды, а лишь удаляет их, чтобы вы могли заспавнить новый. Вам нужно добраться до автосервиса, аренды транспортных средств или вызвать такси.")
HS("Репорты", ".вода", "Ваш транспорт был удален. Вы можете забрать его в автосервисе/гараже, к которому вам нужно добраться самостоятельно.")
HS("Репорты", ".воп", "Вопроса более от вас не увидел, закрываю репорт.")
HS("Репорты", ".донат", "Для вопросов по донату, пожалуйста, обратитесь по почте: help@majestic-rp.ru.")
HS("Репорты", ".др", "Нажмите `"Помощь другого Администратора`". Либо напишите ему в Дискорд.")
HS("Репорты", ".хил", "К сожалению, администрация не поднимает и не лечит игроков, воспользуйтесь услугами ЕМС.")
HS("Репорты", ".хил2", "К сожалению, не видя всей ситуации, мы не вправе лечить, поднимать или добивать игроков. Дождитесь сотрудников EMS либо же окончания таймера смерти. Приносим свои извинения за возможные неудобства.")
HS("Репорты", ".еще", "Есть ли у Вас еще какие-либо вопросы?")
HS("Репорты", ".жб", "Не могу выдавать наказания и выносить вердикты не видя ситуации с самого начала. Если у Вас есть видеофиксация этого нарушения, оформите Тикет в личном кабинете Majestic ID.")
HS("Репорты", ".жба", "Вы можете написать Тикет в личном кабинете Majestic ID, если не согласны с решением администратора.")
HS("Репорты", ".игр", "Игрок был наказан.")
HS("Репорты", ".игр2", "Игроки были наказаны.")
HS("Репорты", ".ид", "Укажите, пожалуйста, ID нарушителя.")
HS("Репорты", ".изв", "Приносим свои извинения за доставленные неудобства.")
HS("Репорты", ".имя", "Ваше имя и фамилия не соответствуют правилам нашего сервера. Пожалуйста, смените ник и отправьте репорт повторно. Если ваш новый ник будет соответствовать правилам, вас выпустят.")
HS("Репорты", ".инв", "Это баг инвентаря, предложите обменяться любому игроку, и ваша проблема будет решена. Если поблизости никого нет, обратитесь ещё раз в репорт, и администрация Вам поможет.")
HS("Репорты", ".кто", "Кто выдал Вам наказание?")
HS("Репорты", ".кур", "Передам кураторам.")
HS("Репорты", ".лсадм", "Чтобы написать администратору, у вас должен быть хотя бы 1 общий сервер, например сервер `"Majestic RP | RU`". Если Вы даже после вступления в него не можете написать администратору, попробуйте проверить свои настройки в дискорде. Настройки - Конфиденциальность: нужно разрешить личные сообщения от участников серверов.")
HS("Репорты", ".мед", "Этот медиа-партнер находится под наблюдением PR ассистента, поэтому я не могу выдать наказание. Вся ответственность за ситуацию переносится на PR ассистента.")
HS("Репорты", ".медия", "Эта медиа-личность сейчас не отвечает на репорты.")
HS("Репорты", ".мкл", "Обратитесь к организаторам MCL в Дискорде.")
HS("Репорты", ".могу", "Могу ли я Вам ещё чем-либо помочь?")
HS("Репорты", ".нак", "Наказал. Приятной игры на Majestic RP.")
HS("Репорты", ".нар", "Рядом находятся другие игроки, которые могут вам помочь. В таких случаях мы не снимаем наручники/стяжки.")
HS("Репорты", ".неактуал", "Увидел, что более неактуально. Закрываю тикет?")
HS("Репорты", ".неам", "Вынужден отказать Вам в амнистии.")
HS("Репорты", ".нев", "Не вижу нарушений, дабы наказать игрока.")
HS("Репорты", ".невидя", "Не видя полной ситуации происходящего - не можем дать корректный ответ, так как каждая ситуация индивидуальна.")
HS("Репорты", ".нейм", "Создайте репорт на имя администратора, от кого вы получили наказание.")
HS("Репорты", ".неком", "Не комментируем действия других администраторов.")
HS("Репорты", ".ненар", "Игрок уже не нарушает. Если есть видеозапись, то оформите Тикет в личном кабинете Majestic ID.{enter}")
HS("Репорты", ".неоф", "Не оффтопьте в обращении.")
HS("Репорты", ".неп", "Не понял суть вашего обращения, опишите Вашу проблему/вопрос подробнее для максимально точного ответа, пожалуйста.")
HS("Репорты", ".нераз", "Не разглашаем эту информацию.")
HS("Репорты", ".неув", "Не увидел нарушений, если у вас есть видеодоказательства - оставьте Тикет в личном кабинете Majestic ID.")
HS("Репорты", ".никпод", "Не увидел нарушений в нике у игрока.")
HS("Репорты", ".обр", "Могу закрывать обращение?")
HS("Репорты", ".офф", "Если продолжите создавать оффтоп в репорт, то буду вынужден выдать наказание за помеху работе администрации.")
HS("Репорты", ".оценка", "Не обсуждаем и не оцениваем работу/наказания других администраторов. По подобным вопросам обратитесь к администратору, ответственному за наказание или разбор ситуации.")
HS("Репорты", ".пер", "Передам ваш запрос.")
HS("Репорты", ".погода", "К сожалению, администрация не контролирует этот процесс. Погода меняется автоматически.")
HS("Репорты", ".пом", "Сейчас помогу Вам, ожидайте.")
HS("Репорты", ".помог", "Помог. Могу закрывать обращение?")
HS("Репорты", ".помогать", "Задача игровой администрации - помогать игрокам и пресекать нарушения, в некоторых ситуациях сразу наказывать игроков не совсем верное решение.")
HS("Репорты", ".при", "Приятной игры и хорошего настроения!")
HS("Репорты", ".реп", "Пожалуйста, уточните ваш вопрос подробнее. Администрация не реагирует на запросы типа `"админ тп`", `"админ можно поговорить`", `"помогите`", `"админ есть вопрос`".")
HS("Репорты", ".репжб", "Чтобы оформить репорт-жалобу, необходимо направить в репорт видео, которое не превышает 2 минут, а также ситуация должна происходить не более 2 часов назад.")
HS("Репорты", ".рж", "Чтобы оформить репорт-жалобу, Вам необходимо написать в репорт: Статик нарушителя, Нарушение, и ссылку на видео.")
HS("Репорты", ".ржб", "Со списком рассмотрения в Репорт-Жалобе можете ознакомиться в Официальных Правилах Проекта: https://clck.su/GLGdv")
HS("Репорты", ".ржб2", "Жалобы, содержащие видеофрагменты продолжительностью более 2 минут, а также неочевидные и сложные нарушения не подлежат рассмотрению через обращение. Стоит оформить Тикет в личном кабинете Majestic ID. Благодарю за понимание.")
HS("Репорты", ".рп", "Извините, но это РП процесс, и мы не можем вмешиваться в него.")
HS("Репорты", ".сид", "Укажите static ID нарушителя.")
HS("Репорты", ".слежка", "Администрация не может следить полностью за всем РП процессом, в случае нарушений от игроков - напишите репорт.")
HS("Репорты", ".спам", "Использование кнопки `"Проблема актуальна`" не ускорит ответ.")
HS("Репорты", ".тгчит", "Вы можете оставить жалобу на подозреваемого игрока в Telegram-боте @CheatHuntersBot, и его проверят.")
HS("Репорты", ".тех", "Если возникли технические проблемы, оформите Тикет в личном кабинете Majestic ID")
HS("Репорты", ".техдс", "Напишите в технический раздел официального дискорд-сервера в канале `"Помощь по игре`" - `"тех-поддержка`". Ссылка на канал: https://discord.com/channels/530693013622489088/696711470783922247")
HS("Репорты", ".утч", "Уточните, пожалуйста.")
HS("Репорты", ".удал", "Администрация не удаляет транспортные средства игроков, за исключением случаев, когда транспорт утонул и не исчезает.")
HS("Репорты", ".удо", "Игрок мог ранее показать Вам удостоверение, и последующие просьбы он может игнорировать. Ввиду того, что я не видел полной ситуации, не смогу вынести вердикт. Вам следует оформить Тикет в личном кабинете Majestic ID")
HS("Репорты", ".урп", "Вы можете узнать эту информацию общаясь с другими игроками или найти её самостоятельно во время игры.")
HS("Репорты", ".фор", "Это нарушение не подлежит рассмотрению через обращение, оставьте Тикет в личном кабинете Majestic ID")
HS("Репорты", ".фор1", "Эта ситуация не подлежит рассмотрению через обращение, оставьте Тикет в личном кабинете Majestic ID")
HS("Репорты", ".фор2", "Это видео не подлежит рассмотрению через обращение, оставьте Тикет в личном кабинете Majestic ID")
HS("Репорты", ".фор3", "Это видео не рассмотреть через обращение, оставьте Тикет в личном кабинете Majestic ID")
HS("Репорты", ".фор4", "По данному видео не вынести быстрое решение через обращение, оставьте Тикет в личном кабинете Majestic ID")
HS("Репорты", ".фор5", "Эта видеозапись не показывает всей ситуации, оставьте Тикет в личном кабинете Majestic ID")
HS("Репорты", ".фор6", "В обращениях принимаются видео до двух минут. Обрежьте видео или отправьте Тикет в личном кабинете Majestic ID")
HS("Репорты", ".форум", "В связи с нагрузкой на сервер мы не можем рассмотреть вашу жалобу на игрока посредством обращения, пожалуйста, оставьте Тикет в личном кабинете Majestic ID. Спасибо за понимание.")
HS("Репорты", ".фун", "Такого функционала на нашем проекте нет. Пожалуйста, оставьте предложение по добавлению на форуме в разделе: `"Предложение по улучшению сервера`".")
HS("Репорты", ".функ", "Этот функционал временно недоступен. Приносим извинения.")
HS("Репорты", ".хант", "Предоставьте доказательства любому администратору с ролью Cheat Hunter в личные сообщения в дискорде.")
HS("Репорты", ".хелпбп", "Администрация не может помогать на заданиях Ивента.")
HS("Репорты", ".хз", "К сожалению, не располагаем этой информацией.")
HS("Репорты", ".чх", "Если у вас есть откат с подозрительным моментом, то вы можете предоставить его тут либо в Telegram боте - @CheatHuntersBot")


HS("Справка по игре", ".хол", "`"Холодный старт`" - при запуске ТС издаёт характерный звук, другим функционалом не обладает.")
HS("Справка по игре", ".фжб", "Не могу рассмотреть из-за нарушения правил подачи. На видео должны быть четко видны игровой HUD, дата и время, а в репорте - статический ID нарушителя и ссылка на доказательства. Оформите репорт-жалобу заново.")
HS("Справка по игре", ".инкас", "Чтобы совместно работать, Вам необходимо быть устроенным на работу (всем), загрузиться, а затем через G пригласить на работу.")
HS("Справка по игре", ".сейф", "Закрывать интерфейс сейфа можно только на ESC. В сейф можно класть до 5 миллионов. Деньги идут из налички. Нельзя продать дом в гос, продать игроку, предложить обмен, выставить на аукцион, если в сейфе есть деньги. Сначала требуется их забрать. Если дом слетает по налогам - деньги из сейфа игрок получает в наличку.")
HS("Справка по игре", ".аукц", "На аукцион вы можете выставить авто/бизнес/дом/квартиру. Во время того, как вы выставляете лот, вы можете лишь ездить на авто. При выставлении дома/квартиры на аукцион вещи из кладовки пропадают, заберите их заранее.")
HS("Справка по игре", ".арынок", "Для того чтобы выставить свое авто на продажу, Вам необходимо приехать на территорию авторынка, выбрать место и нажать на клавишу `"G`" - Авторынок - Выставить на продажу.")
HS("Справка по игре", ".одворк", "Теперь при каждом устройстве на работу Вы получаете соответствующий комплект одежды. Он снимется автоматически при увольнении/прекращении работы. Если же у Вас мед. комплект, то Вам нужно пройти курс лечения.")
HS("Справка по игре", ".одежд", "Вот сайт с разрешенной дополнительной одеждой: https://wiki.majestic-rp.ru/ru/clothes/male?sortBy=isStateAllowed&sortValue=-1")
HS("Справка по игре", ".адр", "Улучшенный эпинефрин (адреналин) поднимает игрока в 2 раза быстрее, чем обычный эпинефрин.")
HS("Справка по игре", ".алис", "Чтобы выключить GPS-ассистента, нажмите F2 - Настройки и выключите GPS-ассистента.")
HS("Справка по игре", ".аним", "Остановите анимацию. Нажмите X > Остановить анимацию или Backspace.")
HS("Справка по игре", ".ар", "После окончания срока аренды авто глушится, и появляется диалоговое меню, где можно продлить аренду.")
HS("Справка по игре", ".аут", "Для подключения Google Authenticator вам нужно в лаунчере нажать на иконку профиля в левом нижнем углу.")
HS("Справка по игре", ".бизограб", "Чтобы ограбить бизнес, вам нужно надеть маску, приобрести оружие и прийти в магазин составом от 2 до 35 человек. Наводиться на NPC (продавца) огнестрельным оружием должен только один человек.")
HS("Справка по игре", ".бинд", "Вы можете настроить бинд клавиш под себя в F2 - Настройки - Бинд клавиш.")
HS("Справка по игре", ".вак", "От вакцины, выданной администрацией, квест не будет засчитан. Ожидайте появления врача.")
HS("Справка по игре", ".верт", "Вертолеты продаются в салоне недалеко от аэропорта.")
HS("Справка по игре", ".вики", "Тут вы можете найти любую информацию о проекте и его системах: https://wiki.majestic-rp.ru/")
HS("Справка по игре", ".вчат", "Система визуализации чата над игроком. Все сообщения из чата будут дублироваться над игроком. В F2 - Настройки - Дополнительно можно включить эту опцию.")
HS("Справка по игре", ".выб", "Выборы назначает Chief Curator State. Голосование проходит в Мэрии на 2-м этаже, сразу после лестницы (на карте флаг USA). Голосовать можно по принципу один голос на один аккаунт.")
HS("Справка по игре", ".гв", "Это режим на Majestic Арене. Можете найти её на карте, возле Гетто.")
HS("Справка по игре", ".гетто", "Для выполнения задания в Гетто, нужно находиться там и убить игрока с оружием. Задание не сработает, если игрок с вами в одной фракции/семье, или если вы пожали руку.")
HS("Справка по игре", ".госдом", "Чтобы продать дом по гос. стоимости, подойдите к двери и нажмите Е. Вы получите 75% от его гос. цены. Если вы не вовремя оплатите налоги или забудете это сделать, дом будет автоматически утрачен.")
HS("Справка по игре", ".гр", "Лидер группы может предоставить код для массового добавления людей в группу. Лидер, заместители и помощники могут ставить метки, клавиши настраиваются в F2 - Настройки - Бинд клавиш. Лидер может передать свой статус другому игроку.")
HS("Справка по игре", ".группа", "Чтобы работать на кооперативной работе, вам необходимо пригласить игроков через приложение `"Группа`" в телефоне.")
HS("Справка по игре", ".дил", "Дилеры - это мероприятия для криминальных и государственных организаций. Они проходят дважды в день с перерывом в 8 часов - в 10:45 и 18:45. Цель мероприятия - вербовка NPC на свою сторону с помощью оружия. Мероприятие проходит в гетто.")
HS("Справка по игре", ".дмк", "Дефибриллятор Mk2 работает как обычный, но с шансом 20% не тратит эпинефрин при реанимации, и его нельзя изъять.")
HS("Справка по игре", ".дон", "Задонатить можно на нашем официальном сайте: majestic-rp.ru/donate")
HS("Справка по игре", ".ежеднев", "1) Голубую награду (каждые 7 дней) можно забрать только после того, как соберете 5 предыдущих наград. 2) Красную награду (каждые 30 дней) можно забрать, если собраны 70% прошлых наград (~21 день).")
HS("Справка по игре", ".ехп2", "Каждый час (у каждого игрока своё время) вам начисляется EXP. Чтобы узнать, сколько осталось до следующего PayDay, откройте F2 - Персонаж - Статистика.")
HS("Справка по игре", ".жап", "Улучшенная (желтая) аптечка восстанавливает 75 хп.")
HS("Справка по игре", ".заж", "Чтобы взломать зажигание, сядьте за руль ТС и нажмите E. Если у вас есть программатор ЭБУ, начнется мини-игра. КД на взлом - 1 час.")
HS("Справка по игре", ".зкайо", "На острове есть несколько точек захвата медицинских, военных и технических материалов. Для захвата вам нужно взять с собой маячки (подберите цвета). Если у вас маячки зелёного цвета, вы можете захватить военные материалы, синие - технические, а красные - медицинские. Захват можно начать в радиусе 50 м от точки погрузки. После активации маячка появится зона захвата, и если вы выйдете за её пределы или все захватчики умрут, маячок уничтожится, а точка вернётся в спокойное состояние. Не забывайте про сигнализацию: если её не выключить, все госструктуры будут оповещены и встретят вас с сопротивлением. Это не повлияет на функциональность захвата. После захвата точка на карте меняет цвет в зависимости от организации захватчиков. Игроки могут забирать материалы с точки и грузить их в личную или арендованную лодку, а в городе перегружать в матовозку.")
HS("Справка по игре", ".зоо", "Система животных. Могут спавниться различные животные, от крыс до оленей по всей карте. Некоторые виды животных можно разделать, чтобы получить мясо, которое можно жарить и употреблять в пищу. Домашних животных, гуляющих по карте, можно гладить.")
HS("Справка по игре", ".зп", "Чтобы получать PayDay, вам нужно иметь свою банковскую карту и быть уволенным со всех работ. Оформить её можно в любом банке.")
HS("Справка по игре", ".износ", "В автомастерской можно починить любую часть авто, если ее состояние 95% или меньше.")
HS("Справка по игре", ".инт", "Популярные интерьеры на карте: `"Особняк у виноградников`" - открытый интерьер без функционала, расположен слева от центра карты. `"Суд`" - открытый интерьер без функционала, рядом с LSPD, используется для заседаний Верховного или окружного суда. `"Университет`" - открытый интерьер без функционала, рядом с Японской мафией. `"Старый офис FIB`" - открытый интерьер без функционала, рядом с EMS.")
HS("Справка по игре", ".кам", "Камеры разбросаны по всей карте. У гос. сотрудников есть вкладка в планшете с использованием камер, через которую они могут выдавать штрафы за превышение скорости. Снять камеру можно с 14:00 до 01:00, для этого нужно состоять в криминальной организации или семье и иметь при себе кусачки и набор отверток.")
HS("Справка по игре", ".кв", "Текущий квест отображается над таймером Majestic Coins. Если его нет, нажмите F6.")
HS("Справка по игре", ".квест", "Мировые и личные квесты можно найти на рынке (на карте обозначены как `"Красный вопрос`"). Личные квесты можно выполнять в любое время, но чтобы участвовать в Мировом квесте и получить дополнительные бонусы, вам нужно успеть выполнить личный квест. Только 5 лучших игроков получат дополнительные бонусы. Каждую неделю доступны 3 мировых и 3 личных квеста. Некоторые квесты, например инкассатор/мусорщик/почтальон, можно выполнять в группе - засчитывается всем участникам.")
HS("Справка по игре", ".квр", "У бота на работе будет кнопка `"Я могу чем-то помочь`". После нажатия на неё откроется квест, который нужно выполнить. После выполнения квеста задание будет засчитано.")
HS("Справка по игре", ".клвл", "При достижении 5-го уровня: 500 MC. При достижении 10-го уровня: 1000 MC. При достижении 15-го уровня: 2000 MC. При достижении 20-го уровня: 3000 MC. При достижении 25-го уровня: 4000 MC. При достижении 30-го уровня: 5000 MC. Каждый следующий уровень после 30-го - 1500 MC.")
HS("Справка по игре", ".кмб", "Чтобы устроиться в силовую гос. структуру, необходимо получить военный билет. Для этого нужно устроиться в SANG и пройти КМБ. Иконка зеленого самолета на карте. Подробнее уточните у старшего состава фракции.")
HS("Справка по игре", ".комт", "Рабочий транспорт можно спавнить только в специально предназначенном автосервисе для коммерческого транспорта.")
HS("Справка по игре", ".кости", "Чтобы играть в кости, вам нужно купить их в любом 24/7. После того как вы купите кости, подойдите к игроку.")
HS("Справка по игре", ".кредит", "Любые финансовые договоры (займы, кредиты и т.д.) не относятся к ООС сделкам. Все подобные сделки игроки совершают на свой страх и риск. Администрация не несет ответственности и не является гарантом сделки.")
HS("Справка по игре", ".куп", "Купоны действуют на все автомобили из Majestic Motors.")
HS("Справка по игре", ".лобби", "Это ваша игра, созданная вами для друзей или обычных игроков, где все правила настраиваете именно вы. Для того чтобы начать, нужно: дать название своему лобби (в графе `"Название лобби`"), выбрать режим (например, Гонка вооружений/Бой насмерть/Захват флага), выбрать карту. Далее вы сможете установить пароль, если не хотите видеть лишних игроков. После всех первичных настроек откроются дополнительные: требование для победы, оружие, время суток, одежда (если выбрать `"Нет`", игрок временно сменит одежду в матче), погодные условия, авто-баланс команд (в случае захвата флага) и другие. Помните, за создание лобби необходимо заплатить от 1.250$ до 2.800$.")
HS("Справка по игре", ".мадж", "Присоединяйтесь к Discord серверу Majestic: discord.gg/majestic.")
HS("Справка по игре", ".марк", "Маркетплейс используется для размещения различных товаров на продажу: транспорт, жилая недвижимость, бизнес, банкоматы, билборды. Каждая карточка с объявлением фиксирует количество просмотров и количество лайков (от игроков, добавивших объявление в избранное). После нажатия на кнопку `"Начать сделку`" откроется модальное окно с информацией о товаре, сумме к оплате и кнопкой для совершения покупки. Есть график, отображающий динамику цен, с возможностью взаимодействия. После покупки товары отправляются в `"Склад хранения`". За размещение объявления взимается плата в 1.000$ за час (от 5к). Возможность покупки лота как за наличные, так и через карту. Администратор может удалить карточку игрока. Игрок может пожаловаться на объявление, и сообщение попадет в обращение.")
HS("Справка по игре", ".маркп", "Раздел торговой площадки. Это формат биржи, на которой торгуются исключительно предметы инвентаря. Есть возможность продления объявления. На торговую площадку можно выставить только предметы из `"Склада хранения`". Можно купить лот как за наличные, так и через карту. В карточке указаны название предмета, минимальная стоимость (обновляется в режиме реального времени) и количество предметов на бирже. Также отображается график `"Медиана цен`", который визуализирует изменения цен за различные периоды времени.")
HS("Справка по игре", ".маяк", "Маячки могут выпасть с `"AirDrop`" или при ограблении 24/7. Шанс выпадения разных маячков различен.")
HS("Справка по игре", ".место", "Чтобы засчитался квест с рыбалкой, рыбачьте на своем уровне рыбалки.")
HS("Справка по игре", ".модел", "Пункт `"Прогрузка моделей`" отвечает за скорость прогрузки текстур при приближении к ним.")
HS("Справка по игре", ".мцл", "Если у Вас есть вопросы касательно организации мероприятий от MCL, свяжитесь с организаторами в личных сообщениях или в дискорде лиги. Организаторы MCL репорт обращения не модерируют.")
HS("Справка по игре", ".нагр", "Все автомобили и одежда из пропуска являются эксклюзивами, их нельзя передавать другим игрокам.")
HS("Справка по игре", ".нал", "Чтобы оплатить налоги на дом, откройте приложение `"Мой дом`" на планшете.")
HS("Справка по игре", ".нарк", "Пакетики Blue и White изготавливаются в помещении свободного назначения, их функционал аналогичен Green, но с разными эффектами.")
HS("Справка по игре", ".нин", "Предметы можно вращать, нажав на пробел. Если дважды нажать по предмету, он будет использован (перемещен в активный слот или надет).")
HS("Справка по игре", ".нов", "Следите за новостями сервера в официальном Discord проекта.")
HS("Справка по игре", ".новичок", "Квест новичка выполняется только один раз на аккаунт. Если вы начали его проходить на другом персонаже, завершите его там. Если вы отменили квест, то повторно взять его будет невозможно.")
HS("Справка по игре", ".новость", "Придите лично в Weazel News.")
HS("Справка по игре", ".обв", "Обвесы можно получить в призах. Первая установка бесплатная. Обвесы можно снимать и устанавливать отдельно. Обвес закрепляется за машиной.")
HS("Справка по игре", ".огр", "Чтобы начать ограбление банка, вам нужно позвонить по номеру: 28121903. Для этого нужно состоять в крайм-организации и быть рядом с банком (вас должно быть минимум 4 человека). Для начала ограбления в инвентаре должен быть `"План банка Fleeca`", который можно получить из AirDrop. Можно грабить один раз в день каждой организацией. После начала ограбления и появления красной иконки банка, прицелитесь в бота и заполните прогресс-бар. После этого будет большая дверь, чтобы её разблокировать, нужно пройти мини-игру со взломом. Для этого используйте `"Программатор ЭБУ`" (крафтится в мастерской). После взлома перед вами будет стойка с деньгами, и для взлома второй двери потребуется `"Ключ карта Fleeca`" или `"Термитная установка`". Ключ карту можно получить из AirDrop. `"Термитная установка`" выпадает из AirDrop или крафтится в мастерской и используется для открытия двери за 2 минуты.")
HS("Справка по игре", ".огр2", "Чтобы открыть дверь в хранилище, возьмите в руки один из предметов. Для взлома ячеек потребуется `"Дрель 1500w`", которую можно крафтить в криминальных организациях или найти после смерти. После успешного взлома ячейки награда выпадет на пол.")
HS("Справка по игре", ".оосзона", "ООС-режим можно включить в F2 - Настройки - Бинд клавиш. Назначив клавишу, при нажатии на неё, если игрок перед вами вышел из игры, вы получите информацию о дате и времени его выхода.")
HS("Справка по игре", ".оружрын", "Боту на рынке можно сдать оружие только с 100% износом.")
HS("Справка по игре", ".отмнов", "Если вы не можете взять квест, нужно отменить старый. Для этого проверьте, активен ли у вас квест: в правом верхнем углу экрана будет отображено, что нужно выполнить (под 200 бесплатными койнами). Если дополнительной информации нет, значит, квест не активен. Квест отменяется в том месте, где вы его брали у NPC. Если вы не видите табличку с койнами, попробуйте нажать F6 несколько раз. Если информация так и не появилась, перезайдите в игру.")
HS("Справка по игре", ".пар", "Положите парашют в быстрый слот, затем перед прыжком нажмите 1, 2 или 3 (в зависимости от слота), после этого ЛКМ, парашют откроется.")
HS("Справка по игре", ".парк", "Чтобы припарковать ТС, за рулем нажмите G - Припарковать.")
HS("Справка по игре", ".пей", "Для выполнения этого задания необходимо быть уволенным со всех функциональных работ. Проверить это можно в F2 - Персонаж - Основное. После увольнения вам будет начисляться пособие по безработице или зарплата в государственной структуре.")
HS("Справка по игре", ".перико", "У всех силовых фракций появилась метка для телепортации, за исключением EMS/WN/GOV. Отделение LSCSD в Сэнди-Шорс также не имеет метки. Каждая фракция телепортируется в одну точку на острове, таким путём и обратно. Вы не сможете телепортироваться на точку другой фракции. Например, если вы из FIB и хотите телепортироваться на территорию LSCSD, у вас не получится. На острове, возле особняка и на его территории, есть машины, вертолёты и квадроциклы, с которыми может взаимодействовать только SANG. Также SANG получил ещё один склад на Кайо-Перико, аналогичный складу на форте. Если на форте будет заполнено 20.000, то и на острове тоже.")
HS("Справка по игре", ".пин", "Чтобы восстановить пин-код, отправляйтесь в банковское отделение, в меню смены нажмите `"Восстановить`".")
HS("Справка по игре", ".подсел", "Чтобы подселить игрока в дом или квартиру, стоя около дома, наведитесь на игрока и нажмите G, затем выберите `"Подселить`".")
HS("Справка по игре", ".работа", "Для выполнения `"КВЕСТА`" на работе нужно подойти к NPC и нажать E. Квесты доступны на всех работах (все зеленые чемоданы на карте).")
HS("Справка по игре", ".роз", "Добавлена система преследования. Чтобы начать преследование, нужно выдать розыск и зайти в Планшет - Фракция - База данных - Начать преследование. На карте появится метка местоположения игрока, которая обновляется каждые 30 секунд. Если игрок, за которым ведется преследование, заходит в другой дименшен/интерьер/выходит из игры - он исчезает с радаров. Если гос. игрок подходит к метке или к игроку - преследование заканчивается.")
HS("Справка по игре", ".руда", "Руда добывается в карьере (F3 > Работа > Карьерщик). Её можно продать экологу на рынке, выставить на маркетплейсе или сдать по семейным контрактам. Новые виды руды открываются с уровнем навыка, самая редкая - золотая.")
HS("Справка по игре", ".рыблиц", "Получить лицензию на рыбалку можно в Мэрии.")
HS("Справка по игре", ".сем", "Планшет - Семья - Информация - Покинуть семью.")
HS("Справка по игре", ".сирена", "Вышку можно взломать, но статус контроля точек не будет обновляться в течение 10 минут. Для взлома необходим `"Программатор ЭБУ`". Взлом происходит в мини-игре. После удачного взлома на мини-карте не будет отображаться статус захвата точек для SANG в течение 10 минут. При неудачном взломе сразу срабатывает сирена. SANG могут восстановить работу вышки, нажав `"Е`" на метке вышки.")
HS("Справка по игре", ".скин", "Оружие скин появляется в донат-инвентаре, его можно будет распылить. Однако при его применении распыление будет невозможно. Чтобы применить скин на оружие: F2 - Магазин - Скины - выберите оружие и скин к нему - Применить. Скин применяется ко всем оружиям выбранного типа. Скин привязывается к игроку, выбить оружие со скином, сбросить, обменять или продать его - невозможно.")
HS("Справка по игре", ".скор", "Гос. сотрудники через камеры выписывают штраф за превышение скорости свыше 160 км/ч. Если за камерой никто не следит, штрафы начисляет система.")
HS("Справка по игре", ".слух", "Функция `"Я не слышу`" предназначена для людей с нарушением слуха или его отсутствием. Злоупотребление этой функцией карается баном вашего персонажа. Отключить её можно в меню F2 - Настройки.")
HS("Справка по игре", ".случ", "В наградах имеются `"Случайные наборы`". При получении приза у игрока будет выбор открыть одну из трёх карт с разным содержимым.")
HS("Справка по игре", ".сов", "Работы для совместного выполнения в группе до 4 человек: строитель, электрик, инкассатор, мусорщик, почтальон, грабитель, пожарный, шахтер, дальнобойщик (с перком `"Конвой`") и угонщик авто. Эти работы можно найти на карте в виде зеленого чемодана. Для выполнения квеста на работе нужно подойти к NPC и нажать E.")
HS("Справка по игре", ".ставка", "Расчёт ставки обычно происходит в течение 6-ти часов. Администрация не управляет процессом расчёта.")
HS("Справка по игре", ".стат", "В F2 - Персонаж - Статистика.")
HS("Справка по игре", ".стрим", "Режим стримера заменяет символы на звездочки, для обычных игроков он бесполезен. Выключается в F2 - Настройки.")
HS("Справка по игре", ".схр", "Склад хранения - это место, в которое попадают предметы, купленные или занесенные игроком для дальнейшей продажи на маркетплейсе. На склад можно выгрузить предметы как из инвентаря, так и из багажника. Склад расположен сбоку здания аукциона и не имеет ограничений по хранению предметов. Выставить предметы со склада на продажу нужно в течение 3 часов, иначе их изымет система. Также можно добавить карточку в избранное. После покупки имущество/предметы могут храниться на складе до 2 дней. При входе в зону маркетплейса склад подсвечивается, и появляется метка на карте.")
HS("Справка по игре", ".счет", "Чтобы узнать номер счёта, откройте инвентарь и наведитесь мышкой на банковскую карту.")
HS("Справка по игре", ".тайн", "По всей карте есть тайники: Механические, Химические и Промышленные, даже на острове. Чтобы открыть тайник, нужно нажать E. Есть определённое время на обновление содержимого. Если вы стоите рядом с тайником постоянно, содержимое не обновится.")
HS("Справка по игре", ".тег", "Возможность тегать людей в чате для удобного РП процесса. Для использования напишите @имя. Если игрока тегнуть, он получит уведомление об этом. Тегаются только ближайшие игроки.")
HS("Справка по игре", ".тест", "В автосалоне выберите авто и нажмите `"Тест-драйв`" в левом нижнем углу.")
HS("Справка по игре", ".толкать", "Транспорт можно толкать, нажав G - Толкать. Если такой функции нет при наведении на авто, этот транспорт толкать нельзя.")
HS("Справка по игре", ".увал", "К сожалению, ничем не можем помочь. Мы увольняем только в случае, если у фракции нет лидера. Дождитесь своего лидера или заместителей.")
HS("Справка по игре", ".угон", "Угон доступен только для крайм-фракций и семей, которые активировали улучшение контрактов для угона автомобилей. Если все условия выполнены, можно начать угон автомобилей. Подробнее в гайде: https://wiki.majestic-rp.ru/ru/posts/ugon-avto")
HS("Справка по игре", ".улучш", "Пока вы не прокачаете определённый контракт или действие в разделе Планшет > Семья > Улучшения, оно не будет доступно в Планшет > Семья > Контракты. Например, нельзя напасть на ФЗ в семье, если улучшение по нападению на ФЗ не разблокировано. Также нельзя открыть контракт Курьер Green, если улучшение для него не активировано.")
HS("Справка по игре", ".флаг", "Командный режим боя, в котором вы сможете противостоять своим оппонентам в равных условиях. В этом режиме вы можете поднимать оружие на `"F`" (по умолчанию), а также купить оружие на заработанные во время матча деньги. Для этого нажмите `"B`". Побеждает команда, которая первой заполнит шкалу очков: очки дают убийства и удержание точек.")
HS("Справка по игре", ".хп", "Перезайдите в игру или купите таблетку у сотрудников EMS.")
HS("Справка по игре", ".цех", "Функциональное мероприятие для криминальных и государственных организаций. Проходит дважды в день с перерывом в 8 часов - в 14:45 и 22:45. Цель мероприятия - захват контрольных точек `"цехов`". Мероприятие проходит в гетто.")
HS("Справка по игре", ".чер", "Червей можно выкопать на любой зоне рыбалки с помощью лопаты. Шанс выпадения червя очень мал. Лопату можно приобрести на рынке у NPC.")
HS("Справка по игре", ".камера", "Камеры могут быть уничтожены игроками, состоящими в бандах с 14:00 до 01:00. Для старта взлома необходимо найти участок с установленными камерами, имея в инвентаре предмет `"Кусачки`" и `"Отвертка`". Для взлома камеры нужен друг.")
HS("Справка по игре", ".маркетплейс", "Информацию о механике маркетплейса вы можете найти тут https://wiki.majestic-rp.ru/post/marketplejs")
HS("Справка по игре", ".даль", "Информацию о работе дальнобойщика вы можете найти тут https://wiki.majestic-rp.ru/post/dalnobojshik")
HS("Справка по игре", ".рыбак", "Информацию о механике рыбалки вы можете найти тут https://wiki.majestic-rp.ru/post/rybak")
HS("Справка по игре", ".гриб", "Информацию о работе грибника вы можете найти тут https://wiki.majestic-rp.ru/post/gribnik")
HS("Справка по игре", ".работы", "Информацию о работах на проекте вы можете найти тут https://wiki.majestic-rp.ru")


HS("Предметы и транспорт", ".акум", "Купите `"Аккумулятор`" и `"Набор инструментов`" на ближайшей заправке, затем подойдите к транспорту, нажмите G -> Капот, затем G -> `"Заменить аккумулятор`".")
HS("Предметы и транспорт", ".болгарка", "Чтобы распилить багажник, подойдите к нему, нажмите G -> `"Нелегальное для авто`" -> `"Распилить дверной замок`". Багажник откроется, и вы сможете взять оттуда коробки с материалами или снаряжением. Взламывать можно не только госматовозки, но и крайм-транспорт. Личный транспорт болгаркой вскрыть нельзя.")
HS("Предметы и транспорт", ".ганлиц", "Лицензию на оружие можно получить в LSPD или LSCSD.")
HS("Предметы и транспорт", ".дрон", "Дрон крафтится у силовых госструктур и Weazel News. Пользоваться им могут только эти организации. Управление: пробел - вверх, Shift - вниз, E - включить/выключить тепловизор.")
HS("Предметы и транспорт", ".дублик", "Чтобы сделать дубликат ключей от авто, купите заготовку в магазине 24/7, затем нажмите G на авто и выберите `"Сделать дубликат`".")
HS("Предметы и транспорт", ".замок", "Купите `"Дверной замок`" в магазине 24/7 и `"Набор инструментов`" на заправке, затем подойдите к транспорту и нажмите G -> `"Починить дверной замок`".")
HS("Предметы и транспорт", ".канистра", "Чтобы использовать канистру, возьмите её в руки, нажмите G на авто и выберите `"Залить топливо`".")
HS("Предметы и транспорт", ".кладв", "Чтобы сделать дубликат ключей от кладовки, купите заготовку в магазине 24/7, затем через G передайте дубликат нужному человеку.")
HS("Предметы и транспорт", ".майки", "Чтобы купить майку под верхнюю одежду, сначала приобретите элемент верхней одежды (например, пиджак). После этого в разделе `"Майки`" станут доступны варианты, подходящие к выбранному элементу.")
HS("Предметы и транспорт", ".масло", "Купите `"Моторное масло`" и `"Набор инструментов`" на ближайшей заправке, затем подойдите к транспорту, нажмите G -> Капот, затем G -> `"Заменить масло`".")
HS("Предметы и транспорт", ".метал", "Металлоискатель становится активным, как только вы берёте его в руки. При обнаружении сокровищ появятся визуальные и звуковые сигналы - от зелёного до красного цвета. Сокровища можно найти на пляжах и архипелагах.")
HS("Предметы и транспорт", ".рац", "Использование: возьмите рацию, введите частоту, нажмите Enter, затем зажмите `"M`" для передачи голоса.")
HS("Предметы и транспорт", ".рация", "Приобрести рацию можно в любом магазине 24/7 в разделе `"Электроника`". За всеми фракциями закреплены частотные диапазоны, которые нельзя занимать. В F2 -> Настройки можно изменить громкость рации.")
HS("Предметы и транспорт", ".рем", "Чтобы починить своё авто, купите `"Набор инструментов`" на любой АЗС, затем через меню G выберите `"Ремонт транспорта`".")
HS("Предметы и транспорт", ".ремонт", "Аккумулятор и масло купите на АЗС, затем откройте капот, нажмите G и выберите нужное действие. Дверной замок продается в магазине 24/7 и чинится без капота: G - Починить дверной замок.")

HS("Работы и локации", ".билл", "NPC Билл находится на рынке около фермы.")
HS("Работы и локации", ".гос", "Вы можете сдать авто на свалку. После сдачи вы получите 50% от гос. стоимости авто. Свалка отмечена на карте как перечеркнутый красный круг.")
HS("Работы и локации", ".грибы", "Чтобы собирать грибы, вам надо приехать на точку `"Грибы`" 1/6 и взять в руки нож.")
HS("Работы и локации", ".зонадрифта", "Зоны для дрифта отмечены на карте значком колеса в огне. В некоторые зоны нужно заезжать по E на точке (синяя метка). Чтобы дрифт засчитывался, на авто должен стоять дрифт-чип.")
HS("Работы и локации", ".лесоруб", "Трудоустройство не требуется: для работы нужен `"Топор`", купить его можно у бота (F3 - Работы - Лесоруб) или у дровосека на рынке. Принцип работы схож с грибниками, точки для сруба деревьев разбросаны по всей карте, каждый уровень привязан к своей точке сбора. Древесину можно продать на рынке.")
HS("Работы и локации", ".пут", "Чтобы найти путеводителя, вам необходимо открыть карту и найти значок в виде человека, машущего рукой. Далее подойдите к нему и нажмите E. Вам будет доступна аренда авто, а также взятие начального квеста.")
HS("Работы и локации", ".рыбмагаз", "Все предметы для рыбалки продаются в рыболовном магазине, они убраны из 24/7. Подсаки купить нельзя, их можно только крафтить в домашних мастерских.")
HS("Работы и локации", ".рын", "Рынок находится в Лос-Сантосе на пляже рядом с качалкой, в Палето-Бэй и на ферме, иконка - палатка. Там вы можете сдавать предметы с фермы, дровосека, грибника и рыбалки.")
HS("Работы и локации", ".спавн", "Спавн новичков находится в Палето-Бэй, Чумашах, Сэнди-Шорс, аэропорту, на автовокзале и у каналов Веспуччи.")
HS("Работы и локации", ".сто", "Степень износа определённых деталей автомобиля можно узнать в автомастерской (иконка гаечного ключа с отверткой на карте).")
HS("Работы и локации", ".фед", "На первом этаже стоит NPC, у которого можно взять задание. Чтобы отбыть срок в федеральной тюрьме, нужно выполнять задачи. Например, помыть туалет. В определённое время тюрьма закрывает клетки на 5 минут, соответственно, в это время отбыть срок нельзя. Клетки закрываются в 20 и 55 минут каждого часа.")
HS("Работы и локации", ".ферм", "На ферме для посадки каждого из растений нужен следующий опыт: Пшеница - 1195 опыта. Картофель - 1690 опыта. Капуста - 2450 опыта. Кукуруза - 3640 опыта. Тыква - 5250 опыта. Бананы - 7840 опыта.")
HS("Работы и локации", ".штраф", "Чтобы оплатить штраф, приезжайте на штрафстоянку в здании DMV и спуститесь вниз. Там будет бот, у которого можно оплатить штраф.")

HS("Навыки персонажа", ".вожден", "Вождение - навык повышается с увеличением времени за рулем. Чем больше Вы водите транспорт, тем быстрее растет навык. Прокачка улучшает управляемость транспортного средства.")
HS("Навыки персонажа", ".вынос", "Выносливость - навык повышается при активном образе жизни. Чем больше Вы бегаете, тем быстрее он растет. При низком уровне персонаж не может прыгнуть дважды и падает. С повышением навыка увеличивается длительность беспрерывного бега и количество прыжков (максимум - 2 на последнем уровне).")
HS("Навыки персонажа", ".дых", "Дыхание - навык увеличивается при длительном нахождении под водой. Чем больше Вы плаваете, тем быстрее он растет. С повышением навыка увеличивается время беспрерывного плавания под водой.")
HS("Навыки персонажа", ".полет", "Пилотирование - навык увеличивается при управлении воздушным транспортом. Чем больше Вы летаете на самолете или вертолете, тем быстрее он растет. Также можно пройти курсы в летной школе (1 раз в 24 часа). Одно занятие дает +10 к навыку, стоимость - 2 000$. С прокачкой улучшается стабильность полета и управляемость воздушным транспортом.")
HS("Навыки персонажа", ".сила", "Сила - навык силы повышается от физических нагрузок. Чем больше Вы занимаетесь в качалке (иконка бегущего человека на карте), тем быстрее повышается навык. Каждые 10% силы дают +0.5 кг к переносимому весу.")
HS("Навыки персонажа", ".скрытн", "Скрытность - навык повышается за успешные уходы от погони (снижение уровня розыска). Чем чаще Вы скрываетесь от полиции, тем быстрее он растет. На максимуме дает 20% шанс, что при взломе зажигания госструктуры не получат уведомление.")
HS("Навыки персонажа", ".стрельба", "Стрельба - навык растет при участии в перестрелках или тренировках. Чем лучше Вы стреляете и попадаете, тем быстрее он повышается. Рекомендуется тренироваться в тире оружейного магазина. Прокачка навыка увеличивает скорость перезарядки и перекатов, а также кучность стрельбы.")

HS("Боевой пропуск и обновления", ".автопилот", "Автопилот работает, если на авто стоит блок автопилота (на всех электромобилях он есть по умолчанию). Зайдите в F2 - Настройки - Бинд клавиш и назначьте удобную клавишу. Затем поставьте метку на карте, сядьте в авто и нажмите эту клавишу.")
HS("Боевой пропуск и обновления", ".арм", "Армреслинг находится в Палето около шерифов, а также около Магазина 24/7 №1.")
HS("Боевой пропуск и обновления", ".багажникавто", "Багажник на крышу - элемент тюнинга. Устанавливается в LSC и увеличивает объем багажника авто.")
HS("Боевой пропуск и обновления", ".байк", "Мотоцикл должен быть Ваш, нажимаете ctrl и едете на заднем колесе.")
HS("Боевой пропуск и обновления", ".болезнь", "Вы не сможете заболеть до 3-го уровня персонажа включительно. Если вас интересует выполнение задания, вы можете заменить его или же повысить уровень персонажа. Более, к сожалению, никак.")
HS("Боевой пропуск и обновления", ".ганг", "Majestic Арена (гангейм) - это место, где можно посоревноваться с другими игроками в навыках стрельбы. На карте находится снизу, а изображен в виде джойстика.")
HS("Боевой пропуск и обновления", ".гособвес", "Государственные обвесы можно поставить на ряд машин в автосервисе вашей фракции или при покупке авто в Автосалоне. После покупки он навсегда привязывается к автомобилю и после ставится/снимается за вирты. Для каждой фракции нужно разблокировать свой обвес. Можно поставить обвес только своей фракции, также после увольнения обвес снимется при переспавне авто. Подходящие автомобили можно найти через новый фильтр в Автосалоне 7/9.")
HS("Боевой пропуск и обновления", ".гособвесгде", "Фракционные автосервисы находятся: LSCSD - В Палетто, EMS - В Сенди-Шорс.")
HS("Боевой пропуск и обновления", ".гособвесдоступ", "Через G можно настроить доступ к зажиганию вашего автомобиля с государственным обвесом. Другие доступы (багажник, спавн и т.д.) остаются только вашими личными. Автомобили с установленными гос. обвесами нельзя продать, передать, передать в семью, для этого нужно снять гос. обвес.")
HS("Боевой пропуск и обновления", ".готов", "Для того чтобы готовить, вам нужен любой дом или апартаменты, 2 уровень персонажа или 2 уровень навыка в собирательстве, строителе или шахтере. Готовые блюда можно использовать для продажи в барах (цены обновляются раз в день после рестарта), для личных контрактов в гос семьях или для личного использования.")
HS("Боевой пропуск и обновления", ".готов2", "Первый этап кулинарии - изучить рецепт. Для этого нужно выложить продукты в правильном порядке (для каждого он свой). Каждая попытка и правильный порядок повышает шанс на изучение. Второй этап - сама готовка. Когда вы выложите продукты и сыграете в мини-игры, запустится таймер готовки. Каждый час его можно ускорять в интерфейсе кухни. Важно забрать готовое блюдо сразу после готовности, так как оно начинает быстро портиться.")
HS("Боевой пропуск и обновления", ".готовконтракт", "Для гос семей доступны новые личные контракты по развозу еды. Они действуют по аналогии с контрактом закладчика в крайм ветке контрактов.")
HS("Боевой пропуск и обновления", ".гриль", "Краснопёрка - 600 г; Лещ - 600 г; Плотва - 600 г; Вобла - 600 г; Коричневый сом - 750 г; из такого веса Вы сможете пожарить 1 рыбу.")
HS("Боевой пропуск и обновления", ".дрифт", "Дрифт-счётчик можно включить через F2 > Настройки > Основное > Дрифт-очки. Он появляется во время управляемого заноса и показывает количество заработанных очков. На карте вы можете увидеть зоны, где можно дрифтить и попасть в список топ-дрифтеров. Для этого нужен дрифт-чип и обязательно дрифтить по отмеченной зоне. В противном случае очки не засчитаются.")
HS("Боевой пропуск и обновления", ".дрифт2", "Очки дрифта идут в статистику при набирании 3000 очков за раз и более.")
HS("Боевой пропуск и обновления", ".животные", "Разделать на мясо можно кроликов, кабанов, оленей, коров, свиней и петухов. Домашних животных, которые гуляют по карте, можно гладить. Животные появляются по всей карте.")
HS("Боевой пропуск и обновления", ".кд", "Перезарядка аренды авто 3 минуты.")
HS("Боевой пропуск и обновления", ".клад", "Для поиска кладов Вам необходим металлоискатель и лопата, купить можно у NPC на рынке. Металлоискатель становится активным, как только Вы берете его в руки. Когда он найдет сокровища, то будут происходить визуальные и звуковые оповещения. От зеленого цвета до красного. Места расположения сокровищ: пляжи и архипелаги.")
HS("Боевой пропуск и обновления", ".маг", "Можете купить в Магазине 24/7, либо на Маркетплейсе.")
HS("Боевой пропуск и обновления", ".нитро", "Система закиси азота (Нитро) - устанавливается на автомобиль в LSC. Используется на Shift и увеличивает скорость ускорения, не влияя на максимальную скорость автомобиля. Сильно изнашивает двигатель авто. Может быть заправлен на АЗС.")
HS("Боевой пропуск и обновления", ".охот", "Для занятия охотой необходимо купить новую лицензию в здании правительства, а также оружие и нож в охотничьем магазине. Там же можно устроиться на работу охотника у отдельного NPC. После трудоустройства в планшете появится новое приложение, через которое можно получать заказы на определенный вид добычи. Но охота доступна и без трудоустройства. От уровня навыка, используемого оружия (обычное оружие не наносит урон животным, а специализированное игрокам) и ножа при разделке добытой дичи зависит то, сколько вы получите мяса, какого качества будет шкура и какой шанс на получение особых трофеев.")
HS("Боевой пропуск и обновления", ".охота", "Присылаю подробный гайд про охоту: https://wiki.majestic-rp.ru/ru/posts/ohota?search=мясн")
HS("Боевой пропуск и обновления", ".охотворк", "Устроиться на работу охотником можно в охотничьем магазине (F3). Для этого требуется 5 уровень персонажа, либо 2 уровень в работах закладчика или грибника. Работа открывает доступ к новому приложению в планшете в котором вы можете брать заказы на определенную добычу, что принесет дополнительную прибыль в виде денег, опыта и очков навыка для улучшения профессии. Охотиться на животных можно и без устройства на работу охотника.")
HS("Боевой пропуск и обновления", ".охотган", "Охотничье оружие практически не наносит урон игрокам, а обычное животным. Также охотничье оружие не выпадает при смерти. Список совместимых животных с оружием можете посмотреть в охотничьем магазине.")
HS("Боевой пропуск и обновления", ".пожар", "Пожарный теперь отдельная работа, не связанная с фракцией EMS. Для устройства нужно получить 9 уровень персонажа, либо 3 ранг на работе угонщика или электрика. После трудоустройства и аренды автомобиля вам будут поступать вызовы. Для того чтобы взять из машины лестницу или огнетушитель, используйте G меню на ваш автомобиль. Если вы играете группой (до 4 человек), то вам будут поступать более сложные вызовы с большей оплатой.")
HS("Боевой пропуск и обновления", ".пожаркар", "Второй автомобиль у работы пожарного открывается с 6 уровня. У него больший бак для воды и три дополнительных водомета, так что тушить возгорания командой быстрее.")
HS("Боевой пропуск и обновления", ".порча", "Все продукты со временем портятся. Чем меньше процентов состояния блюда, тем меньше восстанавливает показателей и тем меньше его цена при продаже.")
HS("Боевой пропуск и обновления", ".резня", "Чтобы разделать животное, Вам необходимо иметь при себе в руках нож (покупается в магазине 24/7), далее подходите к животному и нажимаете G - разделать животное.")
HS("Боевой пропуск и обновления", ".рыба", "Присылаю подробный гайд про рыбалку: https://wiki.majestic-rp.ru/ru/posts/rybak?search=рыбалк")
HS("Боевой пропуск и обновления", ".рюкзакбп", "Новый рюкзак `"Under Armo`" имеет на 6 ячеек больше обычных рюкзаков и переносимый вес в 30кг.")
HS("Боевой пропуск и обновления", ".собир", "Работа собирательства доступна с первого уровня персонажа. В определенных местах на карте могут вырастать следующие культуры: Ягодные кусты, Кусты с травами, водоросли и морепродукты. При приближении к собираемому ресурсу на мини-карте появится блип. Чтобы собрать ресурсы, нужно взять в руки нож и зажать Е. Полученные ресурсы можно продавать торговцу на рынке, игрокам через маркетплейс или использовать в готовке.")
HS("Боевой пропуск и обновления", ".собира", "Присылаю подробный гайд про собирательство: https://wiki.majestic-rp.ru/ru/posts/sobiratel?search=собир")
HS("Боевой пропуск и обновления", ".собиргде", "Места сбора отмечены на интерактивной карте собирательства в вики: https://wiki.majestic-rp.ru/ru/map/gatherer")
HS("Боевой пропуск и обновления", ".угонбп", "Чтобы угнать транспорт, Вам необходимо находиться в криминальной организации. Далее купить программатор ЭБУ на маркетплейсе или создать его в мастерской. Сесть на водительское место и нажать E.")
HS("Боевой пропуск и обновления", ".уник", "Уникальные достижения может получить только один игрок на сервере. Если до выхода обновления шаг достижения уже преодолен, то это достижение не будет получено на этом сервере.")
HS("Боевой пропуск и обновления", ".экрансмерти", "Карточка убийцы - устанавливается в F2 - Скины - Карточка убийцы. Показывается всем, кого вы оставили без сознания.")
HS("Боевой пропуск и обновления", ".янкт", "Если я Вас телепортирую, у Вас сбросится квест. К сожалению, иных способов решения этой проблемы - нет. Нужно телепортировать?")
HS("Боевой пропуск и обновления", ".янкт2", "Я не могу помочь Вам, так как Вы на Квесте в Янктоне. Если я что-либо с Вами сделаю, сбросится квест.")


HS("Наказания", ".нрд", "/ajail  15 NRD{Left 7}")
HS("Наказания", ".нрд30", "/ajail  30 NRD{Left 7}")
HS("Наказания", ".нрд45", "/ajail  45 NRD{Left 7}")
HS("Наказания", ".нрд60", "/ajail  60 NRD{Left 7}")
HS("Наказания", ".нрд90", "/ajail  90 NRD{Left 7}")
HS("Наказания", ".нрп", "/ajail  15 nonRP Поведение{Left 19}")
HS("Наказания", ".нрп30", "/ajail  30 nonRP Поведение{Left 19}")
HS("Наказания", ".нрп45", "/ajail  45 nonRP Поведение{Left 19}")
HS("Наказания", ".нрп60", "/ajail  60 nonRP Поведение{Left 19}")
HS("Наказания", ".нрп90", "/ajail  90 nonRP Поведение{Left 19}")
HS("Наказания", ".дб", "/ajail  30 DB{Left 6}")
HS("Наказания", ".дб45", "/ajail  45 DB{Left 6}")
HS("Наказания", ".дб60", "/ajail  60 DB{Left 6}")
HS("Наказания", ".дб75", "/ajail  75 DB{Left 6}")
HS("Наказания", ".дб90", "/ajail  90 DB{Left 6}")
HS("Наказания", ".дм", "/gunban  5 DM{Left 5}")
HS("Наказания", ".дм120", "/ajail  120 DM{Left 7}")
HS("Наказания", ".пг", "/ajail  35 PG{Left 6}")
HS("Наказания", ".пг60", "/ajail  60 PG{Left 6}")
HS("Наказания", ".пг75", "/ajail  75 PG{Left 6}")
HS("Наказания", ".пг90", "/ajail  90 PG{Left 6}")
HS("Наказания", ".оск", "/ajail  15 OOC Оскорбление.{Left 20}")
HS("Наказания", ".ooc", "/mute  90 OOC in IC.{Left 14}")
HS("Наказания", ".мзз", "/mute  30 Музыка в ЗЗ{Left 15}")
HS("Наказания", ".мзз60", "/mute  60 Музыка в ЗЗ{Left 15}")
HS("Наказания", ".тон", "/mute  30 ПО для изменения тональности голоса.{Left 40}")
HS("Наказания", ".смник", "/ajail  720 До смены ника{Left 18}")
HS("Наказания", ".смпол", "/ajail  720 До смены внешности{Left 23}")
HS("Наказания", ".читс", "/hardban  9999 Cheat{Left 11}")
HS("Наказания", ".уход", "/warn  Уход от RP{Left 11}")
HS("Наказания", ".уходб", "/hardban  4 Уход от RP{Left 13}")

Cfg.Load()
SetupTray()
RegisterLiveHotstrings()
TrgStore.AddCustoms()
TrgStore.ready := true
TrgStore.Sync()
for msg in [0x200, 0x2A3, 0x20A, 0x202, 0x101] ; move, leave, wheel, button up, key up
    OnMessage(msg, ObjBindMethod(Hover, "Queue"))
OnMessage(0xF, (w, l, m, h) => Winter.OnPaint(h))
OnMessage(0x201, (w, l, m, h) => UI.OnLDown(w, l, m, h))
OnMessage(0x6, TransientActivate)
for msg in [0x6, 0x204, 0x207, 0xA1]
    OnMessage(msg, (w, l, m, h) => PgoPage.FilterMessage(w, l, m, h))
OnMessage(0x202, (w, l, m, h) => Clicker.CaptureMouse(w, l, m, h))
OnMessage(0x205, (w, l, m, h) => Clicker.CaptureMouse(w, l, m, h))
OnMessage(0x208, (w, l, m, h) => Clicker.CaptureMouse(w, l, m, h))
OnMessage(0x20C, (w, l, m, h) => Clicker.CaptureMouse(w, l, m, h))
OnMessage(0x232, (w, l, m, h) => Overlay.EndMove(h))
OnMessage(0x20A, (w, l, m, h) => Settings.OnWheel(UI.WheelSteps(w)))
Overlay.Create()
Popup.Init()
Binds.Fixed()
Binds.Apply()
ChatBinds.Apply()
MyBinds.Apply()
Clicker.Apply()
ReportClicker.Apply()
SetTimer(ObjBindMethod(GameSession, "Check"), 90000)
Pgo.Init()
Settings.Show(Th.TakeReopen())
for msg in [0x1E, 0x218]
    OnMessage(msg, ObjBindMethod(Cfg, "ClockChanged"))
Cfg.CheckDate()
Updater.Finish()
AdminNotice.Start()
