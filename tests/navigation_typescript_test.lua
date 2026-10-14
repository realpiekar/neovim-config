local samples = require("navigation_samples")
local tests = {}

tests["TypeScript: relative, aliased and re-exported imports"] = function()
  samples.check({
    ["tsconfig.json"] = [[
      { "compilerOptions": { "baseUrl": ".", "paths": { "@shop/*": ["src/*"] } } }
    ]],
    ["src/models.ts"] = [[
      export class «Invoice» {}
      export const «load» = () => 1;
      export type «Money» = number;
    ]],
    ["src/index.ts"] = [[
      export { ‹Invoice› } from "./models";
      export * from "./models";
    ]],
    ["src/total.ts"] = [[
      export default function «total»() {}
    ]],
    ["app/main.ts"] = [[
      import { ‹Invoice›, load as read } from "../src";
      import { type ‹Money› } from "@shop/models";
      import ‹total› from "../src/total";
      import * as models from "../src/models";
      import { ‹useState:nothing› } from "react";

      const made: ‹Money› = ‹read:load›();
      new ‹Invoice›();
      ‹total›();
      models.‹load›();
      ‹useState:nothing›();
    ]],
    ["zoo/models.ts"] = [[
      export class Invoice {}
      export const load = () => 2;
      export const total = 1;
    ]],
  })
end

tests["TypeScript: the type of the receiver chooses the member"] = function()
  samples.check({
    ["models.ts"] = [[
      export interface Priced {
        «price»: number;
      }
      export class Base {
        «save»() {}
      }
      export class Invoice extends Base implements Priced {
        price = 1;
        «lines»: Line[] = [];
        «pay:Invoice.pay»() {
          this.‹save›();
          super.‹save›();
          return this.‹lines›;
        }
      }
      export class Line {
        «pay:Line.pay»() {}
      }
    ]],
    ["main.ts"] = [[
      import { Invoice, Line, Priced } from "./models";

      function run(invoice: Invoice, lines: Line[], priced: Priced) {
        invoice.‹pay:Invoice.pay›();
        invoice.‹lines›[0].‹pay:Line.pay›();
        priced.‹price›;
        lines.forEach((line) => line.‹pay:Line.pay›());
        for (const each of lines) each.‹pay:Line.pay›();
        new Invoice().‹save›();
        Math.‹max:nothing›(1);
      }
    ]],
  })
end

tests["TSX: components, their properties and assigned parts"] = function()
  samples.check({
    ["Button.tsx"] = [[
      type Props = { «label»: string };
      export const «Button» = ({ label }: Props) => <button>{label}</button>;
      const Icon = () => null;
      Button.«Icon» = Icon;
    ]],
    ["App.tsx"] = [[
      import { ‹Button› } from "./Button";

      export const App = ({ «title» }: { title: string }) => (
        <‹Button› label={‹title›}>
          <Button.‹Icon› />
        </‹Button›>
      );
    ]],
    ["zoo/Button.tsx"] = [[
      export const Button = () => null;
      export const Icon = () => null;
    ]],
  })
end

tests["JavaScript: required modules"] = function()
  samples.check({
    ["models.js"] = [[
      function «load»() {}
      class «Invoice» {}
      module.exports = { load, Invoice };
    ]],
    ["main.js"] = [[
      const { load, Invoice } = require("./models");
      const models = require("./models");
      ‹load›();
      new ‹Invoice›();
      models.‹load›();
      const «inner» = 1;
      ‹inner› + 1;
    ]],
  })
end

return tests
