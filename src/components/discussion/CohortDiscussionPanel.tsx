import { useState } from 'react';
import { Link } from 'react-router-dom';
import {
  ArrowLeft, EyeOff, Flag, Loader2, Lock, MessageSquare, MoreHorizontal, Pencil, Pin, Plus, Trash2, Unlock,
} from 'lucide-react';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import {
  DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuTrigger,
} from '@/components/ui/dropdown-menu';
import { useHubFormat } from '@/lib/hubFormat';
import {
  useDiscussionActions, useDiscussionThread, useDiscussionThreads,
  type DiscussionPost, type PostKind, type ThreadSummary,
} from '@/hooks/useDiscussions';

/**
 * A cohort's discussion board: threads, then a thread with its replies. The same panel
 * serves learners, the classroom's staff and admins; what each may do comes from the server.
 */
export default function CohortDiscussionPanel({ cohortId, initialThreadId = null }: {
  cohortId: string; initialThreadId?: string | null;
}) {
  const [openThread, setOpenThread] = useState<string | null>(initialThreadId);
  return openThread
    ? <ThreadView threadId={openThread} cohortId={cohortId} onBack={() => setOpenThread(null)} />
    : <ThreadList cohortId={cohortId} onOpen={setOpenThread} />;
}

function ThreadList({ cohortId, onOpen }: { cohortId: string; onOpen: (id: string) => void }) {
  const fmt = useHubFormat();
  const { access, data, loading, error } = useDiscussionThreads(cohortId);
  const { postThread } = useDiscussionActions();
  const [composing, setComposing] = useState(false);
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');

  if (loading) return <div className="flex justify-center py-10"><Loader2 className="h-6 w-6 animate-spin text-primary" /></div>;
  if (error) return <p className="text-sm text-destructive">{error.message}</p>;

  const canPost = access === 'member' || access === 'moderator';
  const submit = () => postThread.mutate({ cohortId, title, body }, {
    onSuccess: (id) => { setComposing(false); setTitle(''); setBody(''); onOpen(id); },
  });

  return (
    <div className="space-y-4">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
        <p className="max-w-2xl text-sm text-muted-foreground">
          Ask questions, share what you are working on and help each other. Tutors read along. Be kind; posts that break the
          rules are hidden by staff.
        </p>
        {canPost && <Button size="sm" onClick={() => setComposing(true)}><Plus className="mr-1 h-4 w-4" />New discussion</Button>}
      </div>
      {access === 'reader' && (
        <p className="rounded-lg border border-border bg-muted/40 p-3 text-sm text-muted-foreground">
          You can read this cohort's discussions but not post, because you are not an active member of the cohort.
        </p>
      )}

      {data.length === 0 ? (
        <div className="rounded-lg border border-dashed border-border py-10 text-center text-sm text-muted-foreground">
          <MessageSquare className="mx-auto mb-2 h-6 w-6" />No discussions yet.{canPost && ' Start the first one.'}
        </div>
      ) : (
        <ul className="divide-y divide-border rounded-lg border border-border">
          {data.map((t) => <ThreadRow key={t.id} t={t} onOpen={() => onOpen(t.id)} when={fmt.date(t.last_activity_at, { dateStyle: 'medium' })} />)}
        </ul>
      )}

      <Dialog open={composing} onOpenChange={setComposing}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>New discussion</DialogTitle>
            <DialogDescription>Everyone in the cohort and its tutors can read and reply.</DialogDescription>
          </DialogHeader>
          <div className="space-y-3">
            <div>
              <Label htmlFor="disc-title">Title</Label>
              <Input id="disc-title" className="mt-1.5" maxLength={160} value={title} onChange={(e) => setTitle(e.target.value)}
                     placeholder="e.g. How do I remove duplicate rows in Excel?" />
            </div>
            <div>
              <Label htmlFor="disc-body">Message</Label>
              <Textarea id="disc-body" className="mt-1.5" rows={6} maxLength={5000} value={body} onChange={(e) => setBody(e.target.value)} />
            </div>
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setComposing(false)}>Cancel</Button>
            <Button onClick={submit} disabled={postThread.isPending || !title.trim() || !body.trim()}>
              {postThread.isPending && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Post
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}

function ThreadRow({ t, onOpen, when }: { t: ThreadSummary; onOpen: () => void; when: string }) {
  return (
    <li>
      <button type="button" onClick={onOpen} className="flex w-full items-start justify-between gap-3 p-3 text-left hover:bg-muted/40">
        <div className="min-w-0">
          <p className="flex flex-wrap items-center gap-1.5 font-medium">
            {t.pinned && <Pin className="h-3.5 w-3.5 text-primary" aria-label="Pinned" />}
            {t.locked && <Lock className="h-3.5 w-3.5 text-muted-foreground" aria-label="Locked" />}
            <span className="truncate">{t.title ?? 'Removed'}</span>
            {t.hidden && <Badge variant="outline" className="text-xs">Hidden</Badge>}
            {t.deleted && <Badge variant="outline" className="text-xs">Deleted by author</Badge>}
          </p>
          {t.excerpt && <p className="line-clamp-1 text-sm text-muted-foreground">{t.excerpt}</p>}
          <p className="mt-0.5 text-xs text-muted-foreground">
            {t.author_name}{t.author_is_staff && ' (staff)'} · last activity {when}
          </p>
        </div>
        <span className="flex shrink-0 items-center gap-1 text-sm text-muted-foreground" aria-label={`${t.reply_count} replies`}>
          <MessageSquare className="h-4 w-4" />{t.reply_count}
        </span>
      </button>
    </li>
  );
}

function ThreadView({ threadId, cohortId, onBack }: { threadId: string; cohortId: string; onBack: () => void }) {
  const { data, loading, error } = useDiscussionThread(threadId);
  const { postReply } = useDiscussionActions();
  const [reply, setReply] = useState('');

  if (loading) return <div className="flex justify-center py-10"><Loader2 className="h-6 w-6 animate-spin text-primary" /></div>;
  if (error || !data) {
    return (
      <div className="space-y-3">
        <Button variant="ghost" size="sm" onClick={onBack}><ArrowLeft className="mr-1 h-4 w-4" />All discussions</Button>
        <p className="text-sm text-muted-foreground">{error?.message ?? 'Thread not found.'}</p>
      </div>
    );
  }

  const moderator = data.access === 'moderator';
  const canReply = (data.access === 'member' || moderator) && !data.locked && !data.thread.hidden && !data.thread.deleted;

  return (
    <div className="space-y-4">
      <Button variant="ghost" size="sm" onClick={onBack}><ArrowLeft className="mr-1 h-4 w-4" />All discussions</Button>
      <div className="flex flex-wrap items-center gap-2">
        {data.pinned && <Badge variant="outline"><Pin className="mr-1 h-3 w-3" />Pinned</Badge>}
        {data.locked && <Badge variant="outline"><Lock className="mr-1 h-3 w-3" />Locked</Badge>}
      </div>

      <PostCard kind="thread" post={data.thread} moderator={moderator} locked={data.locked} pinned={data.pinned} cohortId={cohortId} />

      <h4 className="text-sm font-semibold">{data.replies.length} {data.replies.length === 1 ? 'reply' : 'replies'}</h4>
      <div className="space-y-3">
        {data.replies.map((r) => (
          <PostCard key={r.id} kind="reply" post={r} moderator={moderator} locked={data.locked} pinned={false} cohortId={cohortId} />
        ))}
      </div>

      {canReply ? (
        <div className="rounded-lg border border-border p-3">
          <Label htmlFor="disc-reply">Your reply</Label>
          <Textarea id="disc-reply" className="mt-1.5" rows={3} maxLength={5000} value={reply} onChange={(e) => setReply(e.target.value)} />
          <div className="mt-2 flex justify-end">
            <Button size="sm" disabled={postReply.isPending || !reply.trim()}
                    onClick={() => postReply.mutate({ threadId, body: reply }, { onSuccess: () => setReply('') })}>
              {postReply.isPending && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Reply
            </Button>
          </div>
        </div>
      ) : (
        <p className="text-sm text-muted-foreground">
          {data.locked ? 'This thread is locked, so no new replies can be added.' : data.access === 'reader' ? 'You can read but not reply.' : null}
        </p>
      )}
    </div>
  );
}

function PostCard({ kind, post, moderator, locked, pinned, cohortId }: {
  kind: PostKind; post: DiscussionPost; moderator: boolean; locked: boolean; pinned: boolean; cohortId: string;
}) {
  const fmt = useHubFormat();
  const { edit, remove, moderate } = useDiscussionActions();
  const [editing, setEditing] = useState<{ title: string; body: string } | null>(null);
  const [hiding, setHiding] = useState<string | null>(null);
  const removed = post.hidden || post.deleted;
  const canEdit = post.mine && !removed && !locked;

  return (
    <article className={`rounded-lg border p-4 ${post.hidden ? 'border-destructive/30 bg-destructive/5' : 'border-border'}`}
             aria-label={kind === 'thread' ? 'Discussion' : `Reply from ${post.author_name}`}>
      <div className="flex items-start justify-between gap-2">
        <div>
          {kind === 'thread' && post.title && <h3 className="text-lg font-semibold">{post.title}</h3>}
          <p className="text-xs text-muted-foreground">
            <span className="font-medium text-foreground">{post.author_name}</span>
            {post.author_is_staff && <Badge variant="outline" className="ml-1.5 px-1.5 py-0 text-[10px]">Staff</Badge>}
            {' · '}{fmt.date(post.created_at, { dateStyle: 'medium', timeStyle: 'short' })}
            {post.edited && ' · edited'}
          </p>
        </div>
        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button size="sm" variant="ghost" className="h-7 px-2" aria-label="Post actions"><MoreHorizontal className="h-4 w-4" /></Button>
          </DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            {canEdit && (
              <DropdownMenuItem onClick={() => setEditing({ title: post.title ?? '', body: post.body ?? '' })}>
                <Pencil className="mr-2 h-4 w-4" />Edit
              </DropdownMenuItem>
            )}
            {post.mine && !post.deleted && (
              <DropdownMenuItem onClick={() => remove.mutate({ kind, id: post.id })}><Trash2 className="mr-2 h-4 w-4" />Delete</DropdownMenuItem>
            )}
            {moderator && kind === 'thread' && (
              <>
                <DropdownMenuSeparator />
                <DropdownMenuItem onClick={() => moderate.mutate({ kind, id: post.id, action: pinned ? 'unpin' : 'pin' })}>
                  <Pin className="mr-2 h-4 w-4" />{pinned ? 'Unpin' : 'Pin'}
                </DropdownMenuItem>
                <DropdownMenuItem onClick={() => moderate.mutate({ kind, id: post.id, action: locked ? 'unlock' : 'lock' })}>
                  {locked ? <Unlock className="mr-2 h-4 w-4" /> : <Lock className="mr-2 h-4 w-4" />}{locked ? 'Unlock' : 'Lock'}
                </DropdownMenuItem>
              </>
            )}
            {moderator && (
              <DropdownMenuItem onClick={() => (post.hidden ? moderate.mutate({ kind, id: post.id, action: 'unhide' }) : setHiding(''))}>
                <EyeOff className="mr-2 h-4 w-4" />{post.hidden ? 'Unhide' : 'Hide'}
              </DropdownMenuItem>
            )}
            {!post.mine && (
              <DropdownMenuItem asChild>
                <Link to={`/safeguarding?category=online_abuse&cohort=${cohortId}`}><Flag className="mr-2 h-4 w-4" />Report a concern</Link>
              </DropdownMenuItem>
            )}
          </DropdownMenuContent>
        </DropdownMenu>
      </div>

      {post.hidden && (
        <p className="mt-2 text-xs text-destructive">
          Hidden by staff{post.hidden_reason ? `: ${post.hidden_reason}` : ''}.{moderator ? ' Only staff and the author can see it.' : ''}
        </p>
      )}
      {post.deleted && <p className="mt-2 text-xs text-muted-foreground">Deleted by the author{moderator ? '. Shown to staff only.' : '.'}</p>}
      {post.body != null && <p className="mt-2 whitespace-pre-wrap text-sm">{post.body}</p>}

      <Dialog open={Boolean(editing)} onOpenChange={(o) => { if (!o) setEditing(null); }}>
        <DialogContent>
          <DialogHeader><DialogTitle>Edit {kind === 'thread' ? 'discussion' : 'reply'}</DialogTitle></DialogHeader>
          {editing && (
            <div className="space-y-3">
              {kind === 'thread' && (
                <div>
                  <Label htmlFor="edit-title">Title</Label>
                  <Input id="edit-title" className="mt-1.5" maxLength={160} value={editing.title} onChange={(e) => setEditing({ ...editing, title: e.target.value })} />
                </div>
              )}
              <div>
                <Label htmlFor="edit-body">Message</Label>
                <Textarea id="edit-body" className="mt-1.5" rows={6} maxLength={5000} value={editing.body} onChange={(e) => setEditing({ ...editing, body: e.target.value })} />
              </div>
            </div>
          )}
          <DialogFooter>
            <Button variant="outline" onClick={() => setEditing(null)}>Cancel</Button>
            <Button disabled={edit.isPending || !editing?.body.trim() || (kind === 'thread' && !editing?.title.trim())}
                    onClick={() => editing && edit.mutate({ kind, id: post.id, title: editing.title, body: editing.body }, { onSuccess: () => setEditing(null) })}>
              Save
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={hiding !== null} onOpenChange={(o) => { if (!o) setHiding(null); }}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Hide this {kind === 'thread' ? 'discussion' : 'reply'}</DialogTitle>
            <DialogDescription>
              Learners will no longer see it. The author sees the reason. The text is kept for staff. If it raises a safeguarding
              concern, also report it at <Link to="/safeguarding" className="text-primary hover:underline">Report a concern</Link>.
            </DialogDescription>
          </DialogHeader>
          <div>
            <Label htmlFor="hide-reason">Reason</Label>
            <Input id="hide-reason" className="mt-1.5" maxLength={300} value={hiding ?? ''} onChange={(e) => setHiding(e.target.value)}
                   placeholder="e.g. Personal attack; shared another learner's phone number" />
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setHiding(null)}>Cancel</Button>
            <Button variant="destructive" disabled={moderate.isPending || !hiding?.trim()}
                    onClick={() => moderate.mutate({ kind, id: post.id, action: 'hide', reason: hiding ?? '' }, { onSuccess: () => setHiding(null) })}>
              Hide
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </article>
  );
}
