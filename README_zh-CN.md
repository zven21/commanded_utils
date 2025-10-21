# Commanded Utils

[![Hex.pm](https://img.shields.io/hexpm/v/commanded_utils.svg)](https://hex.pm/packages/commanded_utils)
[![Documentation](https://img.shields.io/badge/docs-hexpm-blue.svg)](https://hexdocs.pm/commanded_utils)
[![License](https://img.shields.io/hexpm/l/commanded_utils.svg)](LICENSE)

> 使用 Commanded 构建 CQRS/事件溯源应用的必备工具集

**Commanded Utils** 是一个综合性工具包，用于简化基于 [Commanded](https://github.com/commanded/commanded) 的事件溯源应用开发。它提供了优雅的 DSL、类型安全的命令和事件、自动验证、增强管道、错误处理等功能 - 同时最大限度减少样板代码。

[English Documentation](README.md)

## 特性

- 🎨 **优雅的 DSL** - `defcommand` 和 `defevent` 宏，清晰的声明式定义
- ✅ **类型安全** - 基于 Ecto Schema，自动类型转换和验证
- 🔄 **增强管道** - 简洁的函数式命令增强，约定优于配置
- 📦 **事件版本控制** - 内置事件升级（upcasting）支持，轻松实现事件演化
- 🛡️ **错误处理** - 为事件处理器提供可配置的重试逻辑和失败处理
- 🧰 **辅助函数** - 20+ 个类型转换和 Decimal 运算工具函数
- 📝 **最小化样板代码** - 不再需要冗长的 `defimpl` 块，只需定义 `enrich/1` 函数
- 🏢 **多租户支持** - 可选的租户和创建者字段

## 安装

在 `mix.exs` 中添加 `commanded_utils` 依赖：

```elixir
def deps do
  [
    {:commanded, "~> 1.4"},
    {:commanded_utils, "~> 0.1"}
  ]
end
```

运行 `mix deps.get` 安装依赖。

## 快速开始

### 定义命令（Command）

```elixir
defmodule CreateUser do
  use CommandedUtils.Command

  @required_fields ~w(email)a

  defcommand do
    field :user_id, Ecto.UUID
    field :email, :string
    field :name, :string
    field :age, :integer
  end

  # 可选：在分发前进行增强
  def enrich(cmd) do
    %{cmd | user_id: cmd.user_id || Ecto.UUID.generate()}
  end

  # 可选：自定义验证
  def changeset(struct, attrs) do
    struct
    |> super(attrs)
    |> validate_format(:email, ~r/@/)
    |> validate_number(:age, greater_than: 0)
  end
end
```

### 定义事件（Event）

```elixir
defmodule UserCreated do
  use CommandedUtils.Event

  defevent do
    field :user_id, Ecto.UUID
    field :email, :string
    field :name, :string
  end
end
```

### 使用命令

```elixir
# 验证并创建
{:ok, cmd} = CreateUser.new(%{
  email: "john@example.com",
  name: "John Doe",
  age: 30
})

# 分发到聚合（Aggregate）
MyApp.Router.dispatch(cmd)
```

## 核心概念

### 命令（Commands）

命令代表改变状态的意图。它们在分发前会被验证，并可以用额外数据进行增强。

```elixir
defmodule PlaceOrder do
  use CommandedUtils.Command

  @required_fields ~w(customer_id items)a

  defcommand do
    field :order_id, Ecto.UUID
    field :customer_id, Ecto.UUID
    field :items, {:array, :map}
    field :total_amount, :decimal
  end

  # 多步骤增强
  def enrich(cmd) do
    cmd
    |> ensure_order_id()
    |> calculate_total()
    |> validate_inventory()
  end

  defp ensure_order_id(%{order_id: nil} = cmd) do
    %{cmd | order_id: Ecto.UUID.generate()}
  end
  defp ensure_order_id(cmd), do: cmd

  defp calculate_total(cmd) do
    import CommandedUtils.Helpers
    
    total = 
      cmd.items
      |> Enum.map(&decimal_mult(&1.price, &1.quantity))
      |> Enum.reduce(Decimal.new(0), &Decimal.add/2)
    
    %{cmd | total_amount: total}
  end

  defp validate_inventory(cmd) do
    # 返回 {:error, reason} 中止分发
    # 返回 {:ok, cmd} 或 cmd 继续
    if all_items_in_stock?(cmd.items) do
      {:ok, cmd}
    else
      {:error, :insufficient_inventory}
    end
  end
end
```

### 带版本控制的事件

事件可以随时间演化。Commanded Utils 提供自动升级功能：

```elixir
defmodule OrderPlaced do
  use CommandedUtils.Event

  # 当前版本
  defevent version: 2 do
    field :order_id, Ecto.UUID
    field :customer_id, Ecto.UUID
    field :items, {:array, :map}
    field :payment_method, :string  # v2 新增
  end

  # 将 v1 事件升级到 v2
  def upcast(%{"version" => 1} = params, _metadata, 2) do
    Map.put(params, "payment_method", "credit_card")
  end

  # v1 不需要转换
  def upcast(params, _metadata, 1), do: params
end
```

当从事件存储读取旧事件时，它们会自动升级到最新版本。

### 中间件设置

在路由中添加 Commanded Utils 中间件：

```elixir
defmodule MyApp.Router do
  use Commanded.Commands.Router

  # 添加中间件
  middleware CommandedUtils.Middleware.Logger
  middleware CommandedUtils.Middleware.Enrich

  # 定义聚合和分发
  identify MyApp.UserAggregate, by: :user_id, prefix: "user-"
  dispatch CreateUser, to: MyApp.UserAggregate
end
```

`Enrich` 中间件会自动调用命令模块中定义的 `enrich/1` 函数。

### 带错误处理的投影器（Projector）

```elixir
defmodule MyApp.UserProjector do
  use Commanded.Projections.Ecto,
    application: MyApp.CommandedApp,
    repo: MyApp.Repo,
    name: __MODULE__

  # 可配置的自动重试
  use CommandedUtils.EventHandlerFailureContext,
    max_retries: 5,
    retry_after: 1000,
    skip: true

  import CommandedUtils.Helpers

  alias MyApp.User

  project %UserCreated{} = evt, _meta, fn multi ->
    user = %User{
      id: evt.user_id,
    email: safe_to_string(evt.email),
    name: safe_to_string(evt.name),
    age: safe_to_integer(evt.age)
    }
    
    Ecto.Multi.insert(multi, :user, user)
  end

  project %UserUpdated{} = evt, meta, fn multi ->
    set_fields = [
      name: safe_to_string(evt.name),
      updated_at: meta.created_at
    ]

    Ecto.Multi.update_all(
      multi,
      :user_updated,
      user_query(evt.user_id),
      set: set_fields
    )
  end

  defp user_query(user_id) do
    from(u in User, where: u.id == ^user_id)
  end
end
```

## 辅助函数

Commanded Utils 提供了 30+ 个常用操作的工具函数：

```elixir
import CommandedUtils.Helpers

# 类型转换
safe_to_decimal("10.50")           # #Decimal<10.50>
safe_to_atom("active")             # :active
safe_to_integer("42")              # 42
safe_to_boolean("true")            # true
safe_to_string(:active)            # "active"

# 日期时间解析（使用 Ecto.Type.cast）
{:ok, dt} = parse_utc_datetime("2024-01-01 12:00:00")  # ~U[2024-01-01 12:00:00Z]
{:ok, date} = parse_date("2024-01-01")                 # ~D[2024-01-01]
{:ok, time} = parse_time("12:30:00")                   # ~T[12:30:00]
{:ok, ndt} = parse_naive_datetime("2024-01-01 12:00") # ~N[2024-01-01 12:00:00]

# 日期时间解析（失败时抛出异常）
parse_utc_datetime!("2024-01-01 12:00:00")  # ~U[...] 或抛出异常
parse_date!("2024-01-01")                    # ~D[...] 或抛出异常

# Decimal 运算
decimal_add(10, 5)            # #Decimal<15>
decimal_sub(20, 5)            # #Decimal<15>
decimal_mult(price, quantity) # 安全的乘法
decimal_div(total, count)     # 安全的除法

# Decimal 比较
decimal_gt_zero?(balance)     # true/false
decimal_lt_zero?(balance)     # true/false
decimal_eq_zero?(balance)     # true/false

# UUID 辅助函数
ensure_uuid(nil)              # 生成新的 UUID
ensure_uuid("existing")       # "existing"
```

所有辅助函数都能优雅地处理 `nil` 值，并提供安全的类型转换。

### 在投影器中使用

```elixir
project %OrderCreated{} = evt, _meta, fn multi ->
  # 使用 Ecto.Type.cast 解析日期
  {:ok, order_date} = parse_date(evt.order_date)
  {:ok, due_date} = parse_date(evt.due_date)
  {:ok, created_at} = parse_utc_datetime(evt.created_at)

  order = %Order{
    id: evt.order_id,
    amount: safe_to_decimal(evt.amount),
    status: safe_to_atom(evt.status),
    order_date: order_date,
    due_date: due_date,
    created_at: created_at
  }
  
  Ecto.Multi.insert(multi, :order, order)
end
```

## 配置

全局配置可选字段：

```elixir
# config/config.exs
config :commanded_utils,
  # 始终包含的字段
  required_fields: [:version],
  # 可选字段（可按模块启用）
  optional_fields: [:tenant_id, :creator, :metadata]
```

在特定模块中包含可选字段：

```elixir
defmodule CreateTenantUser do
  use CommandedUtils.Command, include: [:tenant_id, :creator]

  defcommand do
    # tenant_id 和 creator 自动包含
    field :email, :string
  end
end
```

### 聚合（Aggregates）

使用相同的类型系统定义聚合：

```elixir
defmodule MyApp.ItemAggregate do
  @required_fields []
  
  use CommandedUtils.Type  # 复用类型系统
  import CommandedUtils.Helpers
  
  alias Commanded.Aggregate.Multi
  
  # 定义聚合状态
  deftype do
    field :item_id, Ecto.UUID
    field :name, :string
    field :price, :decimal
    field :stock, :integer, default: 0
    field :deleted?, :boolean, default: false
  end
  
  # 命令处理器
  def execute(%__MODULE__{item_id: nil}, %CreateItem{} = cmd) do
    %ItemCreated{
      item_id: cmd.item_id,
      name: cmd.name,
      price: cmd.price
    }
  end
  
  def execute(%__MODULE__{item_id: id} = state, %AdjustStock{item_id: id} = cmd) do
    new_stock = state.stock + cmd.quantity
    
    if new_stock < 0 do
      {:error, :insufficient_stock}
    else
      %StockAdjusted{
        item_id: id,
        quantity: cmd.quantity,
        new_stock: new_stock
      }
    end
  end
  
  # 使用 Multi 返回多个事件
  def execute(%__MODULE__{item_id: id} = state, %UpdateItem{item_id: id} = cmd) do
    state
    |> Multi.new()
    |> Multi.execute(fn _ ->
      %ItemUpdated{
        item_id: id,
        name: cmd.name,
        price: cmd.price
      }
    end)
    |> Multi.execute(fn _ ->
      # 如果价格变化，自动发布价格变动事件
      if decimal_gt_zero?(decimal_sub(cmd.price, state.price)) do
        %PriceIncreased{item_id: id, old_price: state.price, new_price: cmd.price}
      else
        []
      end
    end)
  end
  
  # 状态变更器
  def apply(%__MODULE__{} = state, %ItemCreated{} = evt) do
    %__MODULE__{
      state
      | item_id: evt.item_id,
        name: evt.name,
        price: safe_to_decimal(evt.price)
    }
  end
  
  def apply(%__MODULE__{} = state, %StockAdjusted{} = evt) do
    %__MODULE__{state | stock: evt.new_stock}
  end
  
  def apply(%__MODULE__{} = state, %ItemUpdated{} = evt) do
    %__MODULE__{
      state
      | name: evt.name,
        price: safe_to_decimal(evt.price)
    }
  end
  
  # 生命周期管理
  def after_event(%ItemDeleted{}), do: :stop
  def after_event(_), do: :timer.hours(1)
end
```

**核心特性：**
- ✅ 复用 `CommandedUtils.Type` 定义聚合状态
- ✅ 使用 `Helpers` 进行安全的类型转换
- ✅ 使用 `Commanded.Aggregate.Multi` 返回多个事件
- ✅ 在 `execute/2` 中进行业务逻辑验证
- ✅ 聚合生命周期管理

## 示例

查看[银行账户示例](lib/commanded_utils/examples/bank_account.ex)，了解完整的实现，包括：

- 带验证和增强的命令
- 带版本控制的事件
- 使用 Multi 的聚合实现
- 业务逻辑和状态管理
- 生命周期管理

## 文档

- [API 文档](https://hexdocs.pm/commanded_utils)
- [入门指南](guides/getting-started.md)
- [命令和事件指南](guides/commands-and-events.md)

## 与原生 Commanded 的对比

### 之前（原生 Commanded）

```elixir
# 冗长的 defimpl 用于增强
defmodule CreateUser do
  @derive Jason.Encoder
  defstruct [:user_id, :email, :name]
  
  defimpl Commanded.Middleware.Enrichable, for: __MODULE__ do
    def enrich(%CreateUser{} = cmd, _) do
      # 40+ 行样板代码...
    end
  end
end
```

### 之后（使用 Commanded Utils）

```elixir
# 简洁专注
defmodule CreateUser do
  use CommandedUtils.Command

  @required_fields ~w(email)a

  defcommand do
    field :user_id, Ecto.UUID
    field :email, :string
    field :name, :string
  end

  def enrich(cmd) do
    %{cmd | user_id: cmd.user_id || Ecto.UUID.generate()}
  end
end
```

**减少约 70% 的样板代码**

## 测试

```bash
# 运行所有测试
mix test

# 运行带覆盖率的测试
mix test --cover

# 运行特定测试文件
mix test test/commanded_utils/command_test.exs
```

## 贡献

欢迎贡献！请阅读 [CONTRIBUTING.md](CONTRIBUTING.md) 了解详情。

1. Fork 本仓库
2. 创建特性分支 (`git checkout -b feature/amazing-feature`)
3. 提交更改 (`git commit -m 'Add amazing feature'`)
4. 推送到分支 (`git push origin feature/amazing-feature`)
5. 开启 Pull Request

## 许可证

本项目采用 MIT 许可证 - 查看 [LICENSE](LICENSE) 文件了解详情。

## 致谢

用 ❤️ 构建，作者 [zven21](https://github.com/zven21)

基于 [Commanded](https://github.com/commanded/commanded)

## 相关项目

- [Commanded](https://github.com/commanded/commanded) - Elixir 的 CQRS/ES 框架
- [EventStore](https://github.com/commanded/eventstore) - Commanded 的事件存储
- [Commanded Ecto Projections](https://github.com/commanded/commanded-ecto-projections) - Commanded 的 Ecto 投影

## 支持

- 📖 [文档](https://hexdocs.pm/commanded_utils)
- 💬 [GitHub Issues](https://github.com/zven21/commanded_utils/issues)
- 🐛 [Bug 报告](https://github.com/zven21/commanded_utils/issues/new)

---

**如果觉得有帮助，请给个 Star ⭐！**

