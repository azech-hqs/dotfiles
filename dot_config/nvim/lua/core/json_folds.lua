-- Folding for JSON/JSONC buffers, applied from after/ftplugin/{json,jsonc}.lua.
--
-- Builds on the global treesitter folds from opts.lua: the buffer opens with top-level keys
-- visible, only multi-line values large enough to matter can close, and a closed fold reads
-- e.g. `"items": [ … ],  312 items`.
--
-- Files caught by snacks.nvim's bigfile (see plugin/snacks.lua) have no treesitter, so they
-- fold by indentation instead and a closed fold only shows its line count.
local M = {}

local min_lines = 4 -- a fold must span more than this many lines to close (`:h 'foldminlines'`)

---Split `text` into `{ text, hl_group }` chunks using the treesitter highlight captures.
---@param buf integer
---@param row integer 0-based
---@param text string
---@return [string, string][]
local function highlight_chunks(buf, row, text)
    local chunks = {}
    for col = 0, #text - 1 do
        local hl = "Folded"
        local ok, captures = pcall(vim.treesitter.get_captures_at_pos, buf, row, col)
        if ok then
            for i = #captures, 1, -1 do
                local name = captures[i].capture
                if not vim.startswith(name, "_") and name ~= "spell" and name ~= "nospell" then
                    hl = "@" .. name .. "." .. captures[i].lang
                    break
                end
            end
        end
        local char = text:sub(col + 1, col + 1)
        local last = chunks[#chunks]
        if last and last[2] == hl then
            last[1] = last[1] .. char
        else
            table.insert(chunks, { char, hl })
        end
    end
    return chunks
end

---Count the direct children of the array/object opened at the end of `line`.
---@param buf integer
---@param row integer 0-based
---@param line string
---@return integer? count
---@return string? node_type
local function child_count(buf, row, line)
    local col = line:find("[%[{]%s*$")
    if not col then
        return nil
    end
    local ok, node = pcall(
        vim.treesitter.get_node,
        { bufnr = buf, pos = { row, col - 1 }, ignore_injections = true }
    )
    if not ok or not node then
        return nil
    end
    if node:type() ~= "array" and node:type() ~= "object" then
        node = node:parent()
    end
    if not node or (node:type() ~= "array" and node:type() ~= "object") then
        return nil
    end
    local count = 0
    for child in node:iter_children() do
        if child:named() and child:type() ~= "comment" then
            count = count + 1
        end
    end
    return count, node:type()
end

---'foldtext' for JSON windows: the highlighted first line, the closing bracket, and a size hint.
---@return [string, string][]
function M.foldtext()
    local buf = vim.api.nvim_get_current_buf()
    local fold_start, fold_end = vim.v.foldstart, vim.v.foldend
    local line = vim.fn.getline(fold_start):gsub("%s+$", "")

    if vim.wo.foldmethod ~= "expr" then
        -- indent folds start inside the value, so the opening line is not worth showing
        local indent = line:match("^%s*")
        return { { ("%s… %d lines"):format(indent, fold_end - fold_start + 1), "Comment" } }
    end

    local chunks = highlight_chunks(buf, fold_start - 1, line)
    local count, node_type = child_count(buf, fold_start - 1, line)

    local hint
    if count then
        local closing = vim.trim(vim.fn.getline(fold_end))
        table.insert(chunks, { " … ", "Comment" })
        table.insert(chunks, { closing, "@punctuation.bracket" })
        local noun = node_type == "array" and "item" or "key"
        hint = ("%d %s%s"):format(count, noun, count == 1 and "" or "s")
    else
        hint = ("%d lines"):format(fold_end - fold_start + 1)
    end
    table.insert(chunks, { "  " .. hint, "Comment" })
    return chunks
end

---Configure folding for the current JSON/JSONC buffer and window.
---@param opts? { indent?: boolean } indent: fold by indentation (no treesitter available)
function M.setup(opts)
    local buf = vim.api.nvim_get_current_buf()
    vim.opt_local.foldlevel = 1
    vim.opt_local.foldminlines = min_lines
    vim.opt_local.foldtext = "v:lua.require'core.json_folds'.foldtext()"
    if opts and opts.indent then
        vim.opt_local.foldmethod = "indent"
        -- indent fold levels are indent / 'shiftwidth', so match the file's indentation
        local first = vim.api.nvim_buf_get_lines(buf, 1, 2, false)[1] or ""
        local width = #first:match("^ *")
        if width > 0 then
            vim.opt_local.shiftwidth = width
        end
    end

    local undo = "setlocal foldlevel< foldminlines< foldtext< foldmethod< shiftwidth<"
    vim.b[buf].undo_ftplugin = vim.b[buf].undo_ftplugin
            and (vim.b[buf].undo_ftplugin .. " | " .. undo)
        or undo
end

return M
