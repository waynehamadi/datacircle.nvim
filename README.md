# datacircle.nvim

Find the best GTM APIs from Neovim. This plugin lists every GTM API and the best providers for each one. The plugin also searches every plan. The data comes from [Datacircle](https://datacircle.dev)'s open API. No key, no sign-up.

```
:Datacircle best email-finder 5

Who is best for Employee email

RANK  PROVIDER     PLAN        SCORE  PER 1,000  PRICE
#1    GetProspect  Growth 50k  84.1   $7.98      $399.00/month
#2    GetProspect  Growth 20k  82.2   $9.95      $199.00/month
#3    WizLeads     Kingpin     78.2   $4.99      $499.00/month
#4    WizLeads     Cartel      78.2   $4.49      $449.00/3 months
#5    DataForB2B   Growth      78.1   $0.10      $499.00/month

Showing 5 of 5469 plans
From https://datacircle.dev/best-email-finder-api
```

## Install

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{ "waynehamadi/datacircle.nvim", cmd = "Datacircle" }
```

With Neovim 0.12's `vim.pack`:

```lua
vim.pack.add({ "https://github.com/waynehamadi/datacircle.nvim" })
```

Or with Neovim's built-in packages:

```sh
git clone https://github.com/waynehamadi/datacircle.nvim ~/.local/share/nvim/site/pack/datacircle/start/datacircle.nvim
```

You need Neovim 0.10 or later and `curl`. Run `:checkhealth datacircle` to check Neovim and `curl`. The check also calls the API once.

## Use

```vim
:Datacircle apis                                 " every API, with its best plan
:Datacircle best email-finder                    " who is best for an API
:Datacircle best Employee email 20               " the same API by its name, 20 plans
:Datacircle plans api=email-finder sort=price    " an API's plans, lowest price per 1,000 first
:Datacircle plans apollo                         " plans whose provider or plan name holds "apollo"
:Datacircle provider bright-data                 " one provider's rank and plans on each API
:Datacircle pick                                 " pick an API, then see who is best for it
```

`<Tab>` completes the commands, the APIs and the options of `plans`. `:Datacircle pick` uses `vim.ui.select`. Telescope, fzf-lua or snacks.nvim show the list if you set one of them up for `vim.ui.select`.

Each table opens in a new window. Keys in that window:

| Key | What the key does |
|---|---|
| `<CR>` | On an API, shows who is best for the API. On a plan, shows the plan's provider on every API |
| `o` | Opens the row's page on datacircle.dev in your browser |
| `]]` and `[[` | Show the next page of plans or the page before (`plans` only) |
| `R` | Loads the table again from the API |
| `q` | Closes the table |

## Setup

The plugin works without a setup call. To change a default:

```lua
require("datacircle").setup({
  open = "split",   -- where a table opens: "split", "vsplit", "tab" or "current"
  limit = 10,       -- plans a table shows when you give no limit
  timeout = 30,     -- seconds a call may take
})
```

## Lua

Each function calls the API in the background. The callback `done` gets the API's answer. On a failure, `done` gets `nil` and the API's error message:

```lua
require("datacircle").best("email-finder", { limit = 3 }, function(answer, err)
  if err then return vim.notify(err.message, vim.log.levels.ERROR) end
  for _, plan in ipairs(answer.plans) do
    print(plan.rank, plan.provider, plan.plan, plan.score, plan.perThousand)
  end
end)
```

The other functions are `apis(done)`, `plans({ api, query, sort, limit, offset }, done)` and `provider(provider, done)`. See `:help datacircle-lua`.

## Datacircle API calls

Each command makes one call to https://api.datacircle.dev/v1 ([the API spec](https://api.datacircle.dev/v1/openapi.json)):

| Command | Call |
|---|---|
| `apis` | `GET /apis` |
| `best <api>` | `GET /apis/{slug}/best` |
| `plans` | `GET /plans` |
| `provider <provider>` | `GET /providers/{slug}` |

The API takes 60 calls a minute from one address. The API data is under CC BY 4.0. Credit [Datacircle](https://datacircle.dev) next to the data on your page.

## License

MIT
