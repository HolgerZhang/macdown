# MacDown+ 图表示例 / Diagram examples

在 Markdown 设置中开启围栏代码块，再在渲染设置中开启 Mermaid 和 Graphviz。用 MacDown+ 打开本文可离线查看五张图。关闭图表选项可查看对应源码。

Enable fenced code blocks in Markdown settings, then enable Mermaid and Graphviz in Rendering settings. Open this file in MacDown+ to view five diagrams offline. Turn off a diagram option to see its source.

## Mermaid

下列示例展示流程图、时序图和甘特图。更多写法请查看 [Mermaid](https://github.com/mermaid-js/mermaid)。

These examples cover flowcharts, sequence diagrams and Gantt charts. See [Mermaid](https://github.com/mermaid-js/mermaid) for more syntax.

### 流程图 / Flowchart

```mermaid
graph TD;
A-->B;
A-->C;
B-->D;
C-->D;
```

### 时序图 / Sequence diagram

```mermaid
sequenceDiagram
participant Alice
participant Bob
Alice->>John: Hello John, how are you?
loop Healthcheck
John->>John: Fight against hypochondria
end
Note right of John: Rational thoughts <br/>prevail...
John-->>Alice: Great!
John->>Bob: How about you?
Bob-->>John: Jolly good!
```

### 甘特图 / Gantt chart

```mermaid
gantt
title A Gantt Diagram

section Section
A task           :a1, 2014-01-01, 30d
Another task     :after a1  , 20d
section Another
Task in sec      :2014-01-12  , 12d
Another task      : 24d
```

## Graphviz

代码块的语言名指定布局引擎。使用 `graphviz` 或 `gv` 时按 `dot` 处理。参见 [Graphviz](https://graphviz.org/)。

Use the language on the code fence to choose a layout engine. Both `graphviz` and `gv` select `dot`. See [Graphviz](https://graphviz.org/).

`circo` · `dot` · `fdp` · `neato` · `osage` · `patchwork` · `sfdp` · `twopi`

### 散列表 / Hash table

```dot
digraph G {
nodesep=.05;
rankdir=LR;

node [shape=record,width=1.1,height=.1];
node0 [label = "<f0> |<f1> |<f2> |<f3> |<f4> |<f5> |<f6> | ", height=2.5];

node [width = 1.5];
node1 [label = "{<n> n14 | 719 |<p> }"];
node2 [label = "{<n> a1 | 805 |<p> }"];
node3 [label = "{<n> i9 | 718 |<p> }"];
node4 [label = "{<n> e5 | 989 |<p> }"];
node5 [label = "{<n> t20 | 959 |<p> }"] ;
node6 [label = "{<n> o15 | 794 |<p> }"] ;
node7 [label = "{<n> s19 | 659 |<p> }"] ;

node0:f0 -> node1:n;
node0:f1 -> node2:n;
node0:f2 -> node3:n;
node0:f5 -> node4:n;
node0:f6 -> node5:n;
node2:p -> node6:n;
node4:p -> node7:n;
}
```

### 分组流程图 / Process diagram with clusters


```dot
digraph G {

subgraph cluster0 {
  node [style=filled,color=white];
  style=filled;
  color=lightgrey;
  a0 -> a1 -> a2 -> a3;
  label = "process #1";
}

subgraph cluster1 {
  node [style=filled];
  b0 -> b1 -> b2 -> b3;
  label = "process #2";
  color=blue
}

start -> a0;
start -> b0;
a1 -> b3;
b2 -> a3;
a3 -> a0;
a3 -> end;
b3 -> end;
start [shape=Mdiamond];
end [shape=Msquare];
}

```
