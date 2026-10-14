local branch_bar = require("ui.branch_bar")
local helpers = require("helpers")
local label = require("ui.branch_bar.label")
local terminal = require("ui.terminal")
local equal, git = helpers.equal, helpers.git
local tests = {}

local icon = "\u{e725}"
local wide = 200

branch_bar.setup()

local function shown(columns)
  local item = branch_bar.item(columns or wide)
  return item and vim.trim(item.text) or ""
end

local function expect_branch(expected)
  local text = expected and icon .. " " .. expected or ""
  vim.wait(60000, function()
    return shown() == text
  end, 10)
  equal(text, shown())
end

local function repo_with_topic()
  local repo = helpers.empty_repo()
  for _, branch in ipairs({ "base", "topic", "main" }) do
    git(repo, "switch", "--quiet", "--force-create", branch, branch == "base" and "--" or "base")
    helpers.write(repo .. "/notes.txt", { branch })
    helpers.commit(repo, branch)
  end
  return repo
end

local function open_file(repo, name)
  vim.cmd("edit! " .. vim.fn.fnameescape(repo .. "/" .. (name or "notes.txt")))
end

tests["the branch follows the current file"] = function()
  local one, other = repo_with_topic(), repo_with_topic()
  git(other, "switch", "--quiet", "topic")
  open_file(one)
  expect_branch("main")
  equal(one, branch_bar.root())
  open_file(other)
  expect_branch("topic")
  open_file(one, "folder/not-written-yet.txt")
  expect_branch("main")
end

tests["a buffer without a file has the branch of the current folder"] = function()
  local repo, before = repo_with_topic(), vim.fn.getcwd()
  vim.cmd.enew({ bang = true })
  vim.cmd.cd(repo)
  local inside = shown()
  vim.cmd.cd(vim.fs.dirname(repo))
  local outside, root = shown(), branch_bar.root()
  vim.cmd.cd(before)
  equal({ icon .. " main", "" }, { inside, outside })
  equal(nil, root)
end

tests["a popup keeps the branch of the file under it"] = function()
  open_file(repo_with_topic())
  expect_branch("main")
  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(buf, true, { relative = "editor", row = 1, col = 1, width = 5, height = 1 })
  local over_the_file = shown()
  vim.api.nvim_win_close(win, true)
  equal(icon .. " main", over_the_file)
end

tests["a removed current folder shows nothing"] = function()
  local folder, before = vim.fn.tempname(), vim.fn.getcwd()
  vim.fn.mkdir(folder)
  vim.cmd.enew({ bang = true })
  vim.cmd.cd(folder)
  vim.fn.delete(folder, "d")
  local ok, problem = pcall(branch_bar.update)
  vim.cmd.cd(before)
  assert(ok, problem)
end

tests["a branch changed outside is noticed"] = function()
  local repo = repo_with_topic()
  open_file(repo)
  expect_branch("main")
  git(repo, "switch", "--quiet", "topic")
  expect_branch("topic")
  git(repo, "branch", "--move", "topic", "better")
  expect_branch("better")
  git(repo, "switch", "--quiet", "--detach", "main")
  expect_branch(git(repo, "rev-parse", "HEAD"):sub(1, 8))
end

tests["a worktree has its own branch"] = function()
  local repo = repo_with_topic()
  local tree = repo .. "-tree"
  git(repo, "worktree", "add", "--quiet", tree, "topic")
  open_file(tree)
  expect_branch("topic")
  equal(tree, branch_bar.root())
  git(tree, "switch", "--quiet", "--create", "other")
  expect_branch("other")
end

tests["an unfinished merge, rebase, cherry-pick and revert are shown"] = function()
  local repo = repo_with_topic()
  open_file(repo)
  expect_branch("main")
  local operations = {
    { "merge", "Merging" }, { "rebase", "Rebasing" }, { "cherry-pick", "Cherry-picking" }, { "revert", "Reverting" },
  }
  for _, operation in ipairs(operations) do
    local command, title = unpack(operation)
    assert(not pcall(git, repo, command, "topic"))
    expect_branch("main · " .. title)
    git(repo, command, "--abort")
    expect_branch("main")
  end
end

tests["git is asked when the branch is kept in a reftable"] = function()
  local repo, git_repo = repo_with_topic(), require("git.repo")
  local open = git_repo.open
  git_repo.open = function(_, done)
    done({ head = function(_, answer)
      answer({ branch = "hidden", hash = ("1"):rep(40) })
    end })
  end
  helpers.write(repo .. "/.git/HEAD", { "ref: refs/heads/.invalid" })
  local ok, problem = pcall(open_file, repo)
  git_repo.open = open
  assert(ok, problem)
  expect_branch("hidden")
end

tests["the head read by git is the one read from the files"] = function()
  local repo = repo_with_topic()
  local function heads()
    local by_git = helpers.await(function(done)
      require("git.repo").open(repo, function(found)
        found:head(done)
      end)
    end)
    local by_files = require("git.git_dir").head(repo .. "/.git")
    return { by_git.branch, by_git.operation }, { by_files.branch, by_files.operation }
  end
  equal(heads())
  assert(not pcall(git, repo, "merge", "topic"))
  local by_git, by_files = heads()
  equal({ "main", "merge" }, by_git)
  equal(by_git, by_files)
end

tests["a long name leaves room for the file and the position"] = function()
  local head = { branch = "feature/a-very-long-name-of-a-branch-for-the-status-line" }
  equal(icon .. " feature/a-very-long-…for-the-status-line", label.text(head, wide))
  equal(icon .. " feature/a-…atus-line", label.text(head, 80))
  equal(icon .. " feature/a-ve…-status-line", label.text(head, 100))
  equal(icon, label.text(head, 60))
  head.operation = "merge"
  equal(icon .. " feature/a-very-…he-status-line · Merging", label.text(head, wide))
  equal(icon .. " featu…line · Merging", label.text(head, 80))
  head.operation = "cherry-pick"
  equal(icon .. " Cherry-picking", label.text(head, 80))
end

tests["a left click opens the menu when the button is released, another one returns to the terminal"] = function()
  local repo, open_menu, resume, calls = repo_with_topic(), branch_bar.open_menu, terminal.resume, {}
  open_file(repo)
  expect_branch("main")
  branch_bar.open_menu = function(root)
    calls[#calls + 1] = "menu of " .. vim.fs.basename(root)
  end
  terminal.resume = function()
    calls[#calls + 1] = "resume"
  end
  local before_release = {}
  for _, press in ipairs({ { "l", "<LeftRelease>" }, { "r", "<RightRelease>" } }) do
    branch_bar.click(0, 1, press[1])
    before_release[#before_release + 1] = #calls
    helpers.press(press[2])
    vim.wait(1000, function()
      return #calls > before_release[#before_release]
    end, 5)
  end
  branch_bar.open_menu, terminal.resume = open_menu, resume
  equal({ "menu of " .. vim.fs.basename(repo), "resume" }, calls)
  equal({ 0, 1 }, before_release)
end

return tests
