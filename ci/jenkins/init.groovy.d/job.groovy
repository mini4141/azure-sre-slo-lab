// Creates the payments-ci pipeline from /repo/ci/Jenkinsfile on first start and runs it once.
import jenkins.model.Jenkins
import org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition
import org.jenkinsci.plugins.workflow.job.WorkflowJob

def jenkins = Jenkins.get()
if (jenkins.getItem('payments-ci') == null) {
  def job = jenkins.createProject(WorkflowJob, 'payments-ci')
  job.setDefinition(new CpsFlowDefinition(new File('/repo/ci/Jenkinsfile').text, true))
  job.save()
  job.scheduleBuild2(5)
}
