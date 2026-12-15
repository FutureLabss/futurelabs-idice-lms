import { render, screen, fireEvent, waitFor } from '@testing-library/react';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import RecordingDialog, { RecordingButton } from '@/components/schedule/RecordingDialog';
import { canHaveRecording, isRecordingUrl, type Schedule } from '@/hooks/useSchedules';

const toastError = vi.fn();
const toastSuccess = vi.fn();
vi.mock('sonner', () => ({ toast: { error: (m: string) => toastError(m), success: (m: string) => toastSuccess(m) } }));
vi.mock('@/lib/supabase', () => ({ supabase: {} }));

const base: Schedule = {
  id: 'sch-1', classroom_id: 'c1', cohort_id: 'k1', lesson_id: null, module_id: null, unit_id: null, instructor_id: null,
  title: 'Intro to SQL', scheduled_date: '2026-12-08', start_time: '10:00', end_time: '12:00', location: null,
  meeting_link: null, status: 'completed', created_at: '2026-12-01T00:00:00Z',
};

beforeEach(() => { toastError.mockReset(); toastSuccess.mockReset(); });

describe('recording rules', () => {
  it('allows a recording only for a class that has started and was not cancelled', () => {
    expect(canHaveRecording({ status: 'completed', scheduled_date: '2026-12-08' }, '2026-12-11')).toBe(true);
    expect(canHaveRecording({ status: 'scheduled', scheduled_date: '2026-12-11' }, '2026-12-11')).toBe(true);
    expect(canHaveRecording({ status: 'scheduled', scheduled_date: '2026-12-12' }, '2026-12-11')).toBe(false);
    expect(canHaveRecording({ status: 'cancelled', scheduled_date: '2026-12-08' }, '2026-12-11')).toBe(false);
  });

  it('accepts only full web links, as the database does', () => {
    expect(isRecordingUrl(' https://youtu.be/abc ')).toBe(true);
    expect(isRecordingUrl('youtu.be/abc')).toBe(false);
    expect(isRecordingUrl('javascript:alert(1)')).toBe(false);
    expect(isRecordingUrl('https://drive.google.com/file d')).toBe(false);
  });
});

describe('RecordingDialog', () => {
  it('saves a trimmed link and note, then closes', async () => {
    const onSave = vi.fn().mockResolvedValue(undefined);
    const onClose = vi.fn();
    render(<RecordingDialog schedule={base} onClose={onClose} onSave={onSave} />);
    fireEvent.change(screen.getByLabelText('Recording link'), { target: { value: ' https://youtu.be/abc ' } });
    fireEvent.change(screen.getByLabelText('Note for learners (optional)'), { target: { value: ' Passcode 4k9 ' } });
    fireEvent.click(screen.getByRole('button', { name: 'Save' }));
    await waitFor(() => expect(onSave).toHaveBeenCalledWith('sch-1', 'https://youtu.be/abc', 'Passcode 4k9'));
    expect(toastSuccess).toHaveBeenCalledWith('Recording added. The class has been notified.');
    expect(onClose).toHaveBeenCalled();
  });

  it('refuses a link without https:// and keeps the dialog open', () => {
    const onSave = vi.fn();
    const onClose = vi.fn();
    render(<RecordingDialog schedule={base} onClose={onClose} onSave={onSave} />);
    fireEvent.change(screen.getByLabelText('Recording link'), { target: { value: 'youtu.be/abc' } });
    fireEvent.click(screen.getByRole('button', { name: 'Save' }));
    expect(toastError).toHaveBeenCalledWith('Paste the full link, starting with https://');
    expect(onSave).not.toHaveBeenCalled();
    expect(onClose).not.toHaveBeenCalled();
  });

  it('removes an existing recording', async () => {
    const onSave = vi.fn().mockResolvedValue(undefined);
    render(<RecordingDialog schedule={{ ...base, recording_url: 'https://youtu.be/abc', recording_note: 'x' }} onClose={vi.fn()} onSave={onSave} />);
    expect(screen.getByText('Edit recording')).toBeInTheDocument();
    expect(screen.getByLabelText('Recording link')).toHaveValue('https://youtu.be/abc');
    fireEvent.click(screen.getByRole('button', { name: 'Remove recording' }));
    await waitFor(() => expect(onSave).toHaveBeenCalledWith('sch-1', null, 'x'));
    expect(toastSuccess).toHaveBeenCalledWith('Recording removed');
  });

  it('shows the database error and stays open when saving fails', async () => {
    const onSave = vi.fn().mockRejectedValue(new Error('This class has not happened yet'));
    const onClose = vi.fn();
    render(<RecordingDialog schedule={base} onClose={onClose} onSave={onSave} />);
    fireEvent.change(screen.getByLabelText('Recording link'), { target: { value: 'https://youtu.be/abc' } });
    fireEvent.click(screen.getByRole('button', { name: 'Save' }));
    await waitFor(() => expect(toastError).toHaveBeenCalledWith('This class has not happened yet'));
    expect(onClose).not.toHaveBeenCalled();
  });

  it('labels the table button by whether a recording exists', () => {
    const { rerender } = render(<RecordingButton schedule={base} onClick={vi.fn()} />);
    expect(screen.getByRole('button', { name: 'Add recording' })).toBeInTheDocument();
    rerender(<RecordingButton schedule={{ ...base, recording_url: 'https://youtu.be/abc' }} onClick={vi.fn()} />);
    expect(screen.getByRole('button', { name: 'Edit recording' })).toBeInTheDocument();
  });
});
