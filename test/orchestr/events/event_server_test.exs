# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.EventServerTest do
  use Orchestr.DataCase, async: false

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Events
  alias Orchestr.Events.{Actor, RunLog}
  alias Orchestr.Events.Registry, as: EventRegistry

  @start ~U[2026-11-26 02:00:00.000000Z]

  setup do
    clock = start_supervised!({Agent, fn -> @start end})
    configure(:clock, fn -> Agent.get(clock, & &1) end)
    owner = user_fixture()
    event = event_fixture(owner)
    %{clock: clock, owner: owner, event: event}
  end

  test "starts only a nonempty draft and freezes the planned baseline", ctx do
    assert {:error, :empty_rundown} = run(ctx, :start_event)
    assert logs(ctx) == []
    first = add_item_fixture(ctx.owner, ctx.event, %{planned_duration_seconds: 40})
    second = add_item_fixture(ctx.owner, ctx.event)
    tick(ctx, -30)

    assert {:ok, 3} = run(ctx, :start_event)
    assert {:error, :locked} = run(ctx, :start_event)
    assert {:error, :undo_unavailable} = run(ctx, :undo_last)

    assert %{event: %{status: :live, live_started_at: live_at}, items: [a, b]} = view(ctx)
    assert live_at == DateTime.add(@start, -30)
    assert {a.id, a.baseline_start_at, a.baseline_duration_seconds} == {first.id, @start, 40}

    assert {b.id, b.baseline_start_at, b.baseline_duration_seconds} ==
             {second.id, DateTime.add(@start, 40), 60}

    assert [%{kind: :event_started, at: ^live_at, rev_after: 3}] = logs(ctx)
  end

  @tag :event_race
  test "only one concurrent start from a shared revision succeeds and there is one server", ctx do
    controllers =
      for _ <- 1..2 do
        user = user_fixture()
        member_fixture(ctx.event, user, :controller)
        controller(ctx, user)
      end

    [first | _] = start_event(ctx, 3)
    before = view(ctx).rev
    parent = self()

    tasks =
      for actor <- controllers do
        Task.async(fn ->
          send(parent, {:ready, self()})

          receive do
            {:go, id} -> Events.run(ctx.event.id, actor, {:start_item, id}, expected_rev: before)
          end
        end)
      end

    for _ <- tasks do
      assert_receive {:ready, _pid}, 1000
    end

    Enum.each(tasks, &send(&1.pid, {:go, first.id}))
    assert Enum.sort(Task.await_many(tasks)) == [{:error, :stale}, {:ok, before + 1}]
    assert [{pid, _}] = Registry.lookup(EventRegistry, ctx.event.id)
    assert Process.alive?(pid)
    assert Enum.map(view(ctx).items, & &1.status) == [:running, :pending, :pending]
  end

  @tag :event_race
  test "concurrent first readers share a single lazily started process", ctx do
    assert [] == Registry.lookup(EventRegistry, ctx.event.id)

    workers =
      for _ <- 1..6 do
        Task.async(fn ->
          {:ok, %{rev: 0}} = Events.view(ctx.event.id, ctx.owner)
          [{pid, _}] = Registry.lookup(EventRegistry, ctx.event.id)
          pid
        end)
      end

    assert [_pid] = workers |> Task.await_many() |> Enum.uniq()
  end

  test "rejects intervening pending items and hands off atomically at one timestamp", ctx do
    [first, second, third] = start_event(ctx, 3)

    assert {:error, :revision_required} =
             Events.run(ctx.event.id, ctx.owner, {:start_item, first.id})

    assert {:error, :out_of_order} = run(ctx, {:start_item, second.id})
    assert {:ok, 5} = run(ctx, {:start_item, first.id})
    assert {:error, :out_of_order} = run(ctx, {:start_item, third.id})

    handoff_at = tick(ctx, 75)
    assert {:ok, 6} = run(ctx, {:start_item, second.id})
    assert [a, b, c] = view(ctx).items
    assert {a.status, a.actual_ended_at} == {:done, handoff_at}
    assert {b.status, b.actual_started_at, c.status} == {:running, handoff_at, :pending}

    assert [
             %{kind: :item_finished, item_id: old_id, group_id: group, at: ^handoff_at},
             %{kind: :item_started, item_id: new_id, group_id: group, at: ^handoff_at}
           ] = Enum.filter(logs(ctx), &(&1.rev_after == 6))

    assert {old_id, new_id} == {first.id, second.id}
  end

  test "rolls the handoff back when a log fails, leaves memory unchanged, and emits nothing",
       ctx do
    [first, second] = start_event(ctx, 2)
    assert {:ok, 4} = run(ctx, {:start_item, first.id})
    Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.topic(ctx.event.id))
    snapshot = view(ctx)
    old_logs = logs(ctx)

    Repo.query!("""
    CREATE FUNCTION reject_handoff_log() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN
      NEW.actor_user_id := '00000000-0000-0000-0000-000000000000';
      RETURN NEW;
    END
    $$
    """)

    Repo.query!("""
    CREATE TRIGGER invalid_handoff_actor BEFORE INSERT ON run_logs
    FOR EACH ROW WHEN (NEW.kind = 'item_started') EXECUTE FUNCTION reject_handoff_log()
    """)

    assert {:error, %Ecto.Changeset{}} = run(ctx, {:start_item, second.id})

    assert view(ctx) == snapshot
    assert persistent_items(ctx) == snapshot.items
    assert logs(ctx) == old_logs
    refute_receive {:event_changed, _}
  end

  test "undoes each eligible action using an append-only compensation", ctx do
    [first, second] = start_event(ctx, 2)
    assert {:ok, 4} = run(ctx, {:skip_item, first.id})
    assert_undo(ctx, 5)
    assert [:pending, :pending] == statuses(ctx)
    assert {:error, :undo_unavailable} = run(ctx, :undo_last)

    assert {:ok, 6} = run(ctx, {:start_item, first.id})
    assert_undo(ctx, 7)
    assert [:pending, :pending] == statuses(ctx)

    assert {:ok, 8} = run(ctx, {:start_item, first.id})
    assert {:ok, 9} = run(ctx, {:set_run_note, first.id, "Catatan lama"})
    assert {:ok, 10} = run(ctx, {:finish_item, first.id, "Catatan selesai"})
    assert_undo(ctx, 11)

    assert [%{status: :running, actual_ended_at: nil, run_note: "Catatan lama"}, _] =
             view(ctx).items

    tick(ctx, 150)
    assert {:ok, 12} = run(ctx, {:start_item, second.id})
    assert_undo(ctx, 13)

    assert [
             %{status: :running, actual_ended_at: nil},
             %{status: :pending, actual_started_at: nil}
           ] = view(ctx).items

    history = logs(ctx)
    assert {:ok, 14} = run(ctx, {:delete_item, second.id})
    assert logs(ctx) == history
    assert Enum.any?(history, &(&1.item_id == second.id and &1.kind == :item_started))
  end

  test "accepts only the run note on a done item, and the edit closes undo", ctx do
    [first] = start_event(ctx, 1)
    assert {:ok, 3} = run(ctx, {:start_item, first.id})
    assert {:ok, 4} = run(ctx, {:finish_item, first.id})
    assert {:error, :locked} = run(ctx, {:update_item, first.id, %{title: "Locked"}})
    assert {:error, :locked} = run(ctx, {:delete_item, first.id})
    previous_logs = logs(ctx)
    assert {:ok, 5} = run(ctx, {:set_run_note, first.id, "Catatan setelah selesai"})
    assert [%{status: :done, run_note: "Catatan setelah selesai"}] = view(ctx).items
    assert {:error, :undo_unavailable} = run(ctx, :undo_last)
    assert logs(ctx) == previous_logs
  end

  test "accepts the 120-second boundary, rejects expired actions and edits close undo", ctx do
    [first, second] = start_event(ctx, 2)
    assert {:ok, 4} = run(ctx, {:skip_item, first.id})
    tick(ctx, 120)
    assert_undo(ctx, 5)

    assert {:ok, 6} = run(ctx, {:start_item, first.id})
    tick(ctx, 241)
    assert {:error, :undo_unavailable} = run(ctx, :undo_last)

    assert {:ok, 7} = run(ctx, {:skip_item, second.id})
    assert {:ok, 8} = run(ctx, {:update_item, first.id, %{planned_duration_seconds: 10}})
    assert {:error, :undo_unavailable} = run(ctx, :undo_last)
  end

  test "timing timestamps do not regress when the server clock moves backwards", ctx do
    [first] = start_event(ctx, 1)
    started_at = tick(ctx, 120)
    assert {:ok, 3} = run(ctx, {:start_item, first.id})
    tick(ctx, 60)
    assert {:error, :undo_unavailable} = run(ctx, :undo_last)
    assert {:ok, 4} = run(ctx, {:finish_item, first.id, nil})
    assert [%{actual_started_at: ^started_at, actual_ended_at: ^started_at}] = view(ctx).items
  end

  test "finishes the running item and marks all pending as skipped, then locks the rundown",
       ctx do
    [first | _] = start_event(ctx, 3)
    assert {:ok, 5} = run(ctx, {:start_item, first.id})
    now = tick(ctx, 75)
    assert {:ok, 6} = run(ctx, :finish_event)
    assert %{event: %{status: :finished, finished_at: ^now}, items: [a, b, c]} = view(ctx)
    assert {a.status, a.actual_ended_at} == {:done, now}
    assert Enum.all?([b, c], &(&1.status == :skipped and &1.run_note == "Acara diakhiri"))
    finish_logs = Enum.filter(logs(ctx), &(&1.rev_after == 6))

    assert Enum.map(finish_logs, & &1.kind) == [
             :item_finished,
             :item_skipped,
             :item_skipped,
             :event_finished
           ]

    assert [^now] = finish_logs |> Enum.map(& &1.at) |> Enum.uniq()
    assert [_group] = finish_logs |> Enum.map(& &1.group_id) |> Enum.uniq()

    for command <- [
          {:add_item, %{title: "Baru", planned_duration_seconds: 60}},
          {:start_item, b.id},
          {:delete_item, b.id},
          {:set_run_note, a.id, "Closed"},
          :undo_last,
          :finish_event
        ] do
      assert {:error, :locked} = run(ctx, command)
    end

    assert {:ok, 7} = run(ctx, {:set_evaluation_notes, "Evaluasi"})
    assert finish_logs == Enum.filter(logs(ctx), &(&1.rev_after >= 6))
  end

  test "rechecks policy for timing mutations and only lets members read the full snapshot", ctx do
    editor_user = user_fixture()
    controller_user = user_fixture()
    other = user_fixture()
    member_fixture(ctx.event, editor_user, :editor)
    member_fixture(ctx.event, controller_user, :controller)
    [first] = start_event(ctx, 1)

    editor = %Actor{kind: :editor, event_id: ctx.event.id, user_id: editor_user.id}
    crew = %Actor{kind: :crew, event_id: ctx.event.id, view_role: :panggung}
    control = controller(ctx, controller_user)

    assert {:ok, _view} = Events.view(ctx.event.id, editor)
    assert {:error, :forbidden} = Events.view(ctx.event.id, crew)
    assert {:error, :forbidden} = Events.view(ctx.event.id, other)

    for actor <- [editor, %{editor | kind: :controller}, crew, Actor.owner(other)] do
      assert {:error, :forbidden} =
               Events.run(ctx.event.id, actor, {:start_item, first.id}, expected_rev: 2)
    end

    assert {:ok, 3} = Events.run(ctx.event.id, control, {:start_item, first.id}, expected_rev: 2)
    assert {:error, :forbidden} = Events.run(ctx.event.id, control, :finish_event)
  end

  test "restarts from storage after the process is killed and keeps the snapshot", ctx do
    [first] = start_event(ctx, 1)
    assert {:ok, 3} = run(ctx, {:start_item, first.id})
    before = view(ctx)
    Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.topic(ctx.event.id))
    old_pid = event_pid(ctx)
    monitor = Process.monitor(old_pid)
    Process.exit(old_pid, :kill)

    assert_receive {:DOWN, ^monitor, :process, ^old_pid, :killed}, 1000
    assert_receive {:event_changed, %{kind: :recovered, rev: 3}}, 1000
    refute event_pid(ctx) == old_pid
    assert view(ctx) == before
    assert persistent_items(ctx) == before.items
  end

  test "recovers a successful commit when the process dies before publishing its update", ctx do
    [first] = start_event(ctx, 1)
    Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.topic(ctx.event.id))
    target = ctx.event.id
    handler = make_ref()

    :telemetry.attach(
      handler,
      [:orchestr, :event_server, :committed],
      &__MODULE__.kill_after_commit/4,
      target
    )

    on_exit(fn -> :telemetry.detach(handler) end)

    assert {:error, :unavailable} = run(ctx, {:start_item, first.id})
    assert_receive {:event_changed, %{event_id: ^target, kind: :recovered, rev: 3}}, 1000
    assert %{rev: 3, items: [%{status: :running}]} = view(ctx)
    assert [%{status: :running}] = persistent_items(ctx)
    assert Enum.map(logs(ctx), & &1.kind) == [:event_started, :item_started]
    refute_receive {:event_changed, %{kind: :start_item}}
  end

  test "a burst of event crashes preserves an unrelated event server", ctx do
    survivor = view(ctx)
    survivor_pid = event_pid(ctx)
    supervisor = Process.whereis(Orchestr.Events.EventSupervisor)

    for _ <- 1..4 do
      event = event_fixture(ctx.owner)
      id = event.id
      assert {:ok, %{rev: 0}} = Events.view(id, ctx.owner)
      [{pid, _}] = Registry.lookup(EventRegistry, id)
      Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.topic(id))
      Process.exit(pid, :kill)
      assert_receive {:event_changed, %{event_id: ^id, kind: :recovered, rev: 0}}, 1000
    end

    assert Process.whereis(Orchestr.Events.EventSupervisor) == supervisor
    assert event_pid(ctx) == survivor_pid
    assert view(ctx) == survivor
  end

  test "stops after idle and starts again lazily with the same state", ctx do
    before = view(ctx)
    old_pid = event_pid(ctx)
    monitor = Process.monitor(old_pid)
    configure(:event_idle_timeout_ms, 20)
    assert view(ctx) == before
    assert_receive {:DOWN, ^monitor, :process, ^old_pid, :normal}, 1000
    assert [] == Registry.lookup(EventRegistry, ctx.event.id)

    Application.put_env(:orchestr, :event_idle_timeout_ms, 1_800_000)
    assert view(ctx) == before
    refute event_pid(ctx) == old_pid
  end

  test "member views use the in-memory snapshot without database queries", ctx do
    before = view(ctx)
    reference = make_ref()
    data = {self(), event_pid(ctx), reference}
    :telemetry.attach(reference, [:orchestr, :repo, :query], &__MODULE__.report_query/4, data)
    on_exit(fn -> :telemetry.detach(reference) end)

    assert view(ctx) == before
    refute_receive {:event_query, ^reference}
  end

  @doc false
  def report_query(_event, _measurements, _metadata, {test, pid, reference}) when self() == pid,
    do: send(test, {:event_query, reference})

  def report_query(_event, _measurements, _metadata, _data), do: :ok

  @doc false
  def kill_after_commit(_name, _measurements, %{event_id: event_id}, event_id),
    do: Process.exit(self(), :kill)

  def kill_after_commit(_name, _measurements, _metadata, _event_id), do: :ok

  defp configure(key, value) do
    original = Application.fetch_env(:orchestr, key)
    Application.put_env(:orchestr, key, value)

    on_exit(fn ->
      case original do
        {:ok, value} -> Application.put_env(:orchestr, key, value)
        :error -> Application.delete_env(:orchestr, key)
      end
    end)
  end

  defp controller(ctx, user),
    do: %Actor{kind: :controller, event_id: ctx.event.id, user_id: user.id}

  defp event_pid(ctx),
    do: ctx.event.id |> then(&Registry.lookup(EventRegistry, &1)) |> hd() |> elem(0)

  defp tick(ctx, seconds),
    do:
      Agent.get_and_update(ctx.clock, fn _ ->
        at = DateTime.add(@start, seconds)
        {at, at}
      end)

  defp statuses(ctx), do: Enum.map(view(ctx).items, & &1.status)
  defp persistent_items(ctx), do: Events.get_event_for!(ctx.owner, ctx.event.id).items

  defp start_event(ctx, count) do
    items = for i <- 1..count, do: add_item_fixture(ctx.owner, ctx.event, %{title: "Item #{i}"})
    assert {:ok, _rev} = run(ctx, :start_event)
    items
  end

  defp view(ctx) do
    assert {:ok, snapshot} = Events.view(ctx.event.id, ctx.owner)
    snapshot
  end

  defp run(ctx, command),
    do: Events.run(ctx.event.id, ctx.owner, command, expected_rev: view(ctx).rev)

  defp logs(ctx) do
    Repo.all(
      from log in RunLog,
        where: log.event_id == ^ctx.event.id,
        order_by: [asc: log.rev_after, asc: fragment("(?) ->> 'sequence'", log.payload)]
    )
  end

  defp assert_undo(ctx, rev) do
    before = logs(ctx)
    assert {:ok, ^rev} = run(ctx, :undo_last)
    assert after_undo = logs(ctx)
    assert Enum.drop(after_undo, -1) == before
    assert %{kind: :undo, rev_after: ^rev} = List.last(after_undo)
  end
end
