local M = {}
local state = require "typr.state"
local words = require "typr.constants.words"
local phrases = require "typr.constants.phrases"

local symbols = {
  "!",
  '"',
  "#",
  "$",
  "%",
  "&",
  "'",
  "(",
  ")",
  "*",
  "+",
  ",",
  "-",
  ".",
  "/",
  ":",
  ";",
  "<",
  "=",
  ">",
  "?",
  "@",
  "[",
  "\\",
  "]",
  "^",
  "_",
  "`",
  "{",
  "|",
  "}",
  "~",
}

local punct_symbolslen = #symbols

local gen_random_word = function()
  local word = ""
  local length = math.random(1, 7)

  for _ = 1, length do
    local randomChar = string.char(math.random(97, 122))
    word = word .. randomChar
  end

  return word
end

M.gen_word = function()
  local word
  local frequency = math.random(1, 4)
  local config = state.config
  local wordslen = #words

  if frequency == 4 and state.config.numbers then
    word = tostring(math.random(1, 1000))
  else
    word = config.random and gen_random_word() or words[math.random(1, wordslen)]
  end

  if state.config.symbols then
    local tmp_i = math.random(0, punct_symbolslen)
    local symbol = tmp_i > 0 and symbols[tmp_i] or ""
    word = word .. symbol
  end

  return word
end

M.words_to_lines = function(session)
  local lines = {}
  local maxw = state.w_with_pad

  for i = 1, session.linecount do
    local lineWords = {}
    local lineLength = 0

    while lineLength < maxw do
      local word = M.gen_word()
      if lineLength + #word + 1 > maxw then
        break
      end
      table.insert(lineWords, word)
      lineLength = lineLength + #word + 1 -- +1 for the space
    end

    local str = table.concat(lineWords, " ")
    if i < session.linecount then
      str = str .. " "
    end
    table.insert(lines, str)
  end

  return lines
end

M.phrases_to_lines = function(session)
  local data = state.config.phrases or phrases
  local maxw = state.w_with_pad
  local datalen = #data
  local phrase = data[math.random(1, datalen)]
  local lines = { "" }

  while session.linecount >= #lines do
    for _, v in ipairs(vim.split(phrase, " ")) do
      local arrlen = #lines
      local lastline_len = #lines[arrlen]

      if lastline_len + #v + 2 > maxw then
        local space =  arrlen == session.linecount and "" or " "
        lines[arrlen] = lines[arrlen] .. space
        table.insert(lines, v)
      else
        local space = lastline_len == 0 and "" or " "
        lines[arrlen] = lines[arrlen] .. space .. v
      end
    end

    phrase = data[math.random(1, datalen)]
  end

  return vim.list_slice(lines, 1, session.linecount)
end

M.mode_funcs = {
  words = M.words_to_lines,
  phrases = M.phrases_to_lines,
  lessons = function(session)
    return require("typr.lessons").gen_lines(session)
  end,
}

M.gen_lines_diff = function(line, userline)
  local result = {}
  local userlinelen = #userline
  local croppedline = line:sub(1, userlinelen)

  for i = 1, #croppedline do
    local char = line:sub(i, i)
    local expected = userline:sub(i, i)

    local status = char == expected and "Added" or "Removed"

    local resultlen = #result

    if expected ~= char and expected == " " then
      expected = "x"
    end

    if resultlen > 0 and result[resultlen][2] == status then
      result[resultlen][1] = result[resultlen][1] .. expected
    else
      table.insert(result, { expected, status })
    end
  end

  table.insert(result, { line:sub(#userline + 1), "commentfg" })

  return result
end

return M
