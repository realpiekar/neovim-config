local samples = require("definition_samples")

local tests = {}

local ecma_source = [[
  import thing from "thing";
  const loaded = require("loaded");
  export const LIMIT = 1;
  let count = 2;
  export const load = async (path) => { const local = 1; };
  export default function main() { function inner() {} }
  class Invoice { total = 1; #secret = 2; pay() {} static make() {} }
  const service = { name: "x", list() {}, find: () => {}, nested: { deep() {} } };
  exports.shared = function () {};
  exports.options = { retry() {} };
  exports.main = main;
  Invoice.prototype.old = function () {};
  Order.prototype = { cancel() {} };
  (function () { function wrapped() {} })();
]]

local ecma_definitions = [[
  constant LIMIT
  variable count
  function load
  function main
  class Invoice
  property Invoice.total
  property Invoice.#secret
  method Invoice.pay
  method Invoice.make
  constant service
  method service.list
  method service.find
  method service.nested.deep
  function shared
  constant options
  method options.retry
  method Invoice.old
  method Order.cancel
  function wrapped
]]

for _, language in ipairs({ "javascript", "typescript", "tsx" }) do
  tests[language .. " and its relatives"] = function()
    samples.check(language, ecma_source, ecma_definitions)
  end
end

tests["typescript has types"] = function()
  samples.check("typescript", [[
    interface Payable { due: number; pay(amount: number): void }
    type Options = { deep: { hidden: number }; retry(): void };
    enum State { Paid, Open = "open" }
    abstract class Service { constructor(private readonly client: Client, plain: string) {} abstract run(): void }
    namespace Billing { export function round() {} }
    declare function native(value: number): string;
  ]], [[
    interface Payable
    property Payable.due
    method Payable.pay
    type Options
    property Options.deep
    method Options.retry
    enum State
    case State.Paid
    case State.Open
    class Service
    method Service.constructor
    property Service.client
    method Service.run
    namespace Billing
    function Billing.round
    function native
  ]])
end

tests["lua"] = function()
  samples.check("lua", [[
    local api = require("api")
    local M = {}
    local limit, width = 1, 2
    local options = { depth = { most = 1 }, on_change = function() end }
    local function helper() local inner = 1 end
    function M.open() local function nested() end end
    function Panel:close() end
    M.toggle = function() end
    M.count = 1
    return M
  ]], [[
    variable limit
    variable width
    variable options
    method options.on_change
    function helper
    function M.open
    method Panel.close
    function M.toggle
    field M.count
  ]])
end

tests["bash"] = function()
  samples.check("bash", [[
    ROOT=/tmp
    export NAME="x"
    build() { local target=1; inside=2; }
    function clean { rm -r out; }
    if true; then MODE=fast; fi
    CC=gcc make all
  ]], [[
    variable ROOT
    variable NAME
    function build
    function clean
    variable MODE
  ]])
end

tests["sql"] = function()
  samples.check("sql", [[
    CREATE TABLE billing.invoices (id int);
    CREATE TABLE "Order Lines" (id int);
    CREATE OR REPLACE VIEW paid AS SELECT id FROM invoices;
    CREATE MATERIALIZED VIEW totals AS SELECT 1 AS one;
    CREATE FUNCTION add_tax(amount int) RETURNS int AS $$ SELECT amount $$ LANGUAGE sql;
    CREATE PROCEDURE settle() LANGUAGE sql AS $$ SELECT 1 $$;
  ]], [[
    table billing.invoices
    table Order Lines
    view paid
    view totals
    function add_tax
    procedure settle
  ]])
end

return tests
