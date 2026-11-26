# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Tokens do
  @moduledoc "Issues URL-safe bearer credentials and compares their stored digests."

  @doc "Generates 32 random bytes encoded as an unpadded URL-safe token."
  @spec generate() :: String.t()
  def generate, do: Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)

  @doc "Validates canonical encoding before returning its SHA-256 digest."
  @spec digest(term()) :: {:ok, binary()} | :error
  def digest(token) when is_binary(token) and byte_size(token) == 43 do
    case Base.url_decode64(token, padding: false) do
      {:ok, <<_::256>> = bytes} ->
        if Base.url_encode64(bytes, padding: false) == token do
          {:ok, :crypto.hash(:sha256, token)}
        else
          :error
        end

      _ ->
        :error
    end
  end

  def digest(_token), do: :error

  @doc "Compares two fixed-length digests using Plug's constant-time primitive."
  @spec matches?(term(), term()) :: boolean()
  def matches?(<<_::256>> = digest, <<_::256>> = stored),
    do: Plug.Crypto.secure_compare(digest, stored)

  def matches?(_digest, _stored), do: false
end
