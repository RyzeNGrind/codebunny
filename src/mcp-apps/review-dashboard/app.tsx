// src/mcp-apps/review-dashboard/app.tsx
// Interactive review dashboard for Cursor agent chat via MCP Apps protocol.
import { McpApp, Chart, Table, MermaidDiagram } from '@modelcontextprotocol/apps';

// Interactive review dashboard rendered in Cursor agent chat
export const ReviewDashboard: McpApp = () => {
  return (
    <McpApp title="CodeBunny Review Dashboard">
      {/* Real-time metrics chart */}
      <Chart
        type="line"
        data={{
          labels: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'],
          datasets: [{
            label: 'PRs Reviewed',
            data: [12, 19, 15, 25, 22],
          }],
        }}
      />

      {/* Active reviews table */}
      <Table
        columns={['PR', 'Status', 'Issues Found', 'Action']}
        rows={[
          ['#123', '✅ Complete', '3', <button key="view-123">View</button>],
          ['#124', '🔄 In Progress', '0', <button key="resume-124">Resume</button>],
        ]}
      />

      {/* Mermaid architecture diagram */}
      <MermaidDiagram>
        {`
          graph TD
            A[GitHub Webhook] --> B[CodeBunny]
            B --> C[MCP: deebo]
            B --> D[MCP: chuck-norris]
            B --> E[MCP: coderabbit]
            C --> F[Review Comments]
            D --> F
            E --> F
        `}
      </MermaidDiagram>
    </McpApp>
  );
};

export default ReviewDashboard;
