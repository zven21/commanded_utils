defmodule CommandedUtilsTest do
  use ExUnit.Case
  doctest CommandedUtils

  test "greets the world" do
    assert CommandedUtils.hello() == :world
  end
end
