# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.TokensTest do
  use ExUnit.Case, async: true

  alias Orchestr.Tokens

  test "generates distinct canonical tokens backed by 32 random bytes" do
    samples = for _ <- 1..64, do: Tokens.generate()
    assert length(Enum.uniq(samples)) == 64

    for token <- samples do
      assert byte_size(token) == 43
      assert {:ok, <<_::256>>} = Base.url_decode64(token, padding: false)
      assert Tokens.digest(token) == {:ok, :crypto.hash(:sha256, token)}
    end
  end

  test "only valid digests of equal length can match" do
    token = Tokens.generate()
    assert :error = Tokens.digest(token <> "=")
    assert :error = Tokens.digest(String.duplicate("!", 43))
    assert {:ok, hash} = Tokens.digest(token)
    assert {:ok, different} = Tokens.digest(Tokens.generate())
    assert Tokens.matches?(hash, hash)
    refute Tokens.matches?(hash, different)
    refute Tokens.matches?(hash, token)
  end
end
