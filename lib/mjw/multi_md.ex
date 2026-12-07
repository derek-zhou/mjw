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
    # the cursor position
    cursor: 0,
    # auto-inc sequence id used as key
    sequence: 0
  ]

  alias Mjw.Parser

  @doc """
  build a new MultiMd from markdown texts
  """
  def from_text("") do
    %__MODULE__{
      segments: %{0 => ""},
      htmls: %{0 => ""},
      order: [0],
      cursor: 0,
      sequence: 1
    }
  end

  def from_text(text) do
    texts = String.split(text, "\n\n")
    count = Enum.count(texts)

    %__MODULE__{
      segments: list_to_map(texts),
      htmls: texts |> Enum.map(&html/1) |> list_to_map(),
      order: Enum.map(0..(count - 1), & &1),
      sequence: count,
      cursor: count - 1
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
  set the cursor location. If new cursor location is illegal, keep the old one.
  """
  def set_cursor(%__MODULE__{segments: segments} = editor, cursor) do
    cond do
      Map.has_key?(segments, cursor) -> %{editor | cursor: cursor}
      true -> editor
    end
  end

  @doc """
  replace the text as pointed by the cursor with the new text.
  If the new text is blank, and if the segment is not the only one, delate the segment
  returns {editor, updated?}
  """
  def replace_with(editor, text \\ "")

  def replace_with(%__MODULE__{cursor: nil} = editor, _text), do: {editor, false}

  def replace_with(
        %__MODULE__{segments: segments, htmls: htmls, cursor: cursor, order: order} = editor,
        text
      ) do
    text = String.trim(text)
    old_text = segments[cursor]

    cond do
      text != "" && text != old_text ->
        {%{
           editor
           | segments: %{segments | cursor => text},
             htmls: %{htmls | cursor => html(text)}
         }, true}

      text != "" ->
        {editor, false}

      order == [cursor] && old_text == "" ->
        {editor, false}

      order == [cursor] ->
        {%{editor | segments: %{segments | cursor => ""}, htmls: %{htmls | cursor => ""}}, true}

      true ->
        segments = Map.delete(segments, cursor)
        htmls = Map.delete(htmls, cursor)
        order = List.delete(order, cursor)
        cursor = find_legal_key(segments, cursor - 1) || hd(order)
        {%{editor | segments: segments, htmls: htmls, order: order, cursor: cursor}, true}
    end
  end

  @doc """
  insert a blank segment after the cursor, and set cursor at the new segment. If cursor is not
  found, insert at the end
  """
  def insert_after(
        %__MODULE__{
          segments: segments,
          htmls: htmls,
          order: order,
          sequence: sequence,
          cursor: cursor
        } = editor
      ) do
    %{
      editor
      | segments: Map.put(segments, sequence, ""),
        htmls: Map.put(htmls, sequence, ""),
        sequence: sequence + 1,
        order: insert_item_after(order, cursor, sequence),
        cursor: sequence
    }
  end

  @doc """
  move the text as pointed by cursor up one step in the list
  returns {editor, updated?}
  """
  def move_up(%__MODULE__{cursor: nil} = editor), do: {editor, false}

  def move_up(%__MODULE__{order: order, cursor: cursor} = editor) do
    case move_value_up(order, cursor) do
      ^order -> {editor, false}
      new_order -> {%{editor | order: new_order}, true}
    end
  end

  @doc """
  move the text as pointed by cursor down one step in the list
  returns {editor, updated?}
  """
  def move_down(%__MODULE__{cursor: nil} = editor), do: {editor, false}

  def move_down(%__MODULE__{order: order, cursor: cursor} = editor) do
    case Enum.reverse(move_value_up(Enum.reverse(order), cursor)) do
      ^order -> {editor, false}
      new_order -> {%{editor | order: new_order}, true}
    end
  end

  defp move_value_up([], _), do: []
  defp move_value_up([key | rest], key), do: [key | rest]
  defp move_value_up([front, key | rest], key), do: [key, front | rest]
  defp move_value_up([front | rest], key), do: [front | move_value_up(rest, key)]

  defp insert_item_after([], _cursor, item), do: [item]
  defp insert_item_after([head | rest], head, item), do: [head, item | rest]

  defp insert_item_after([head | rest], cursor, item) do
    [head | insert_item_after(rest, cursor, item)]
  end

  defp find_legal_key(_map, -1), do: nil

  defp find_legal_key(map, key) do
    if Map.has_key?(map, key), do: key, else: find_legal_key(map, key - 1)
  end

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
