package vm

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"time"
)

// qmp is a connection to QEMU's control socket (QEMU Machine Protocol:
// JSON lines; the server greets, the client turns on commands with
// qmp_capabilities, then each command gets a return or an error, with
// events in between).
type qmp struct {
	c net.Conn
	r *bufio.Reader
}

func dialQMP(ctx context.Context, path string) (*qmp, error) {
	var d net.Dialer
	c, err := d.DialContext(ctx, "unix", path)
	if err != nil {
		return nil, err
	}
	if dl, ok := ctx.Deadline(); ok {
		c.SetDeadline(dl)
	} else {
		c.SetDeadline(time.Now().Add(5 * time.Second))
	}
	q := &qmp{c: c, r: bufio.NewReader(c)}
	var greet struct {
		QMP json.RawMessage `json:"QMP"`
	}
	if err := q.read(&greet); err != nil || greet.QMP == nil {
		c.Close()
		return nil, errors.New("not a QMP socket")
	}
	if err := q.Do("qmp_capabilities", nil, nil); err != nil {
		c.Close()
		return nil, err
	}
	return q, nil
}

func (q *qmp) Close() error { return q.c.Close() }

func (q *qmp) read(v any) error {
	line, err := q.r.ReadBytes('\n')
	if err != nil {
		return err
	}
	return json.Unmarshal(line, v)
}

// Do runs a command; out gets its return value (nil: ignored).
func (q *qmp) Do(cmd string, args any, out any) error {
	req := map[string]any{"execute": cmd}
	if args != nil {
		req["arguments"] = args
	}
	data, _ := json.Marshal(req)
	if _, err := q.c.Write(append(data, '\n')); err != nil {
		return err
	}
	for {
		var r struct {
			Return json.RawMessage `json:"return"`
			Error  *struct {
				Class string `json:"class"`
				Desc  string `json:"desc"`
			} `json:"error"`
			Event string `json:"event"`
		}
		if err := q.read(&r); err != nil {
			return err
		}
		switch {
		case r.Event != "":
			continue
		case r.Error != nil:
			return fmt.Errorf("QEMU: %s", r.Error.Desc)
		}
		if out != nil && r.Return != nil {
			return json.Unmarshal(r.Return, out)
		}
		return nil
	}
}
