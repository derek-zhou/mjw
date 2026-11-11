defmodule Mjw.MultiMd do
  @moduledoc """
  I am a editor on a markdown file. The file is broken into segments, seperated by empty
  line. Each segment can be edited individually and segments can be rearranged.
  """

  defstruct [
    # map from key to segment, whuch is a markdown text
    segments: %{},
    # map of key to html segment
    htmls: %{},
    # the order of keys
    order: [],
    # auto-inc sequence id used as key
    sequence: 0
  ]

  alias Mjw.Parser

  @doc """
  build a new MultiMd from markdown texts
  """
  def from_text(text) do
    texts = String.split(text)
    count = Enum.count(texts)

    %__MODULE__{
      segments: list_to_map(texts),
      htmls: texts |> Enum.map(&html/1) |> list_to_map(),
      order: Enum.map(0..(count - 1), & &1),
      sequence: count
    }
  end

  @doc """
  get the plain text represantation of this editor
  """
  def to_text(%__MODULE__{segments: segments, order: order}) do
    order
    |> Enum.map(&Map.get(segments, &1))
    |> Enum.join("\n\n")
  end

  @doc """
  get the html representation of this editor
  """
  def to_html(%__MODULE__{htmls: htmls, order: order}) do
    order
    |> Enum.map(&Map.get(htmls, &1))
    |> Enum.join("\n")
  end

  @doc """
  convert from text to html directly
  """
  def text_to_html(text), do: text |> from_text() |> to_html()

  @doc """
  replace the text as pointed by anchor with the new text
  """
  def replace_with(
        %__MODULE__{segments: segments, htmls: htmls} = editor,
        text,
        anchor
      ) do
    %{
      editor
      | segments: %{segments | anchor => text},
        htmls: %{htmls | anchor => html(text)}
    }
  end

  @doc """
  insert some text after the anchor. If anchor is nil, insert at the beginning.
  If anchor is not found, insert it at the end
  """
  def insert_after(
        %__MODULE__{segments: segments, htmls: htmls, order: order, sequence: sequence} = editor,
        text,
        anchor
      ) do
    %{
      editor
      | segments: %{segments | sequence => text},
        htmls: %{htmls | sequence => html(text)},
        sequence: sequence + 1,
        order: insert_item_after(order, anchor, sequence)
    }
  end

  @doc """
  delete the text at anchor. no-op if anchor is not found
  """
  def delete(%__MODULE__{segments: segments, htmls: htmls, order: order} = editor, anchor) do
    %{
      editor
      | segments: Map.delete(segments, anchor),
        htmls: Map.delete(htmls, anchor),
        order: List.delete(order, anchor)
    }
  end

  @doc """
  move the text as pointed by anchor up one step in the list
  """
  def move_up(%__MODULE__{order: order} = editor, anchor) do
    %{editor | order: move_value_up(order, anchor)}
  end

  @doc """
  move the text as pointed by anchor down one step in the list
  """
  def move_down(%__MODULE__{order: order} = editor, anchor) do
    %{editor | order: Enum.reverse(move_value_up(Enum.reverse(order), anchor))}
  end

  defp move_value_up([], _), do: []
  defp move_value_up([key | rest], key), do: [key | rest]
  defp move_value_up([front, key | rest], key), do: [key, front | rest]
  defp move_value_up([front | rest], key), do: [front | move_value_up(rest, key)]

  defp insert_item_after(list, nil, item), do: [item | list]
  defp insert_item_after([], _anchor, item), do: [item]
  defp insert_item_after([head | rest], head, item), do: [head, item | rest]

  defp insert_item_after([head | rest], anchor, item),
    do: [head | insert_after(rest, anchor, item)]

  defp html(text) do
    case parse(text) do
      :error -> "illegal markdown syntax"
      ast -> XmlBuilder.generate(ast, format: :none, empty: :squeezed)
    end
  end

  defp parse(str) do
    try do
      {_, res} = str |> String.trim() |> Parser.parse()
      res.ast
    rescue
      _ -> :error
    end
  end

  defp list_to_map(list) do
    list
    |> Enum.with_index(fn item, index -> {index, item} end)
    |> Map.new()
  end
end
