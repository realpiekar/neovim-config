local check = require("occurrence_samples").check
local tests = {}

tests["typescript: block scopes, var and destructuring"] = function()
  check("typescript", [[
    function show(«total»: number) {
      if (‹total›) {
        const total = 1;
        print(total);
      }
      return `${‹total›} total`;
    }
  ]], [[
    function show(rows: number[]) {
      if (rows) {
        var «total» = 1;
      }
      «total»++;
      return () => ‹total›;
    }
    print(total);
  ]], [[
    function show() {
      return () => ‹arguments›.length + ‹arguments›[0];
    }
    function other() { return arguments.length; }
  ]], [[
    function show({ «total», b: renamed, ...rest }: Props, [first, other]: number[]) {
      return { ‹total›, other: ‹total›, total: 1 };
    }
  ]], [[
    function show(props: Props) {
      const { b: «total» = 1 } = props;
      for (const total of props.rows) print(total);
      try { load(); } catch (total) { print(total); }
      [«total», props.total] = [1, 2];
      return ‹total› as number;
    }
  ]], [[
    const add = («total», other = ‹total›) => ‹total› + other;
    const sum = total => total;
  ]])
end

tests["typescript: members and object keys"] = function()
  check("typescript", [[
    interface Priced { ‹total›: number }
    class Invoice implements Priced {
      «total» = 0;
      add(total: number) {
        this.«total» += total;
        return { «total»: total };
      }
      show() { return total + this.other?.‹total›; }
    }
  ]], [[
    class Invoice {
      constructor(private «total»: number, other: number) { print(‹total›, other); }
      show() { return this.‹total› + total; }
    }
  ]])
end

tests["typescript: types, imports and generics"] = function()
  check("typescript", [[
    import { type ‹Invoice›, a as b } from "invoice";
    function load(kind: ‹Invoice›): Promise<‹Invoice›> { return new ‹Invoice›(); }
  ]], [[
    interface Box<‹Item›> { item: ‹Item›; map(item: ‹Item›): void }
    type Other<Item> = Item[];
  ]], [[
    enum ‹Color› { Red }
    print(‹Color›.Red);
  ]])
end

tests["typescript: keywords, literals and comments are not names"] = function()
  check("typescript", [[
    ×const value ×= ×1×; ×// value
    ×function show(): ×void { ×return ×this.value ×+ ×"va×lue" ×+ ×null; }
    ×class A { ×constructor() {} }
  ]])
end

tests["tsx: components, attributes and tags"] = function()
  check("tsx", [[
    const App = ({ «total», on }: Props) => (
      <div total={‹total›}>{‹total›}</div>
    );
  ]], [[
    const «Item» = () => null;
    const App = () => <div><‹Item› /><‹Item›></‹Item›></div>;
  ]], [[
    const App = (div: string) => <‹div›>{div}</‹div›>;
  ]])
end

tests["javascript: variables, members and imports"] = function()
  check("javascript", [[
    function show(«total», rows) {
      const inner = function (total) { return total; };
      «total» += rows.total;
      return { ‹total›, key: ‹total› };
    }
  ]], [[
    class Invoice {
      «total» = 1;
      add(total) { this.«total» += total; }
    }
    invoice.‹total›;
  ]], [[
    import ‹load›, { read as write } from "load";
    export const show = () => ‹load›(read);
  ]], [[
    const App = ({ «total» }) => <Item total={‹total›} />;
  ]])
end

return tests
