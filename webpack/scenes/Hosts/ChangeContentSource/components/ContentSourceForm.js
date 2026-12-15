import React from 'react';
import { FormattedMessage } from 'react-intl';
import { useSelector } from 'react-redux';
import {
  ActionGroup,
  Alert,
  Button,
  Form,
  Grid,
  GridItem,
  Content,
} from '@patternfly/react-core';
import { SimpleSelect } from '@patternfly/react-templates';
import { translate as __ } from 'foremanReact/common/I18n';
import PropTypes from 'prop-types';
import { selectJobInvocationPath } from '../selectors';
import { selectEnvironmentPaths } from '../../../ContentViews/components/EnvironmentPaths/EnvironmentPathSelectors';
import MultiCVEnvForm from './MultiCVEnvForm';

const ContentSourceSelect = ({
  contentSources,
  selections,
  onSelect,
  isDisabled,
}) => (
  <div className="content_source_section">
    <Content>{__('Content source')}</Content>
    <SimpleSelect
      initialOptions={contentSources.map(cs => ({
        value: cs.id,
        content: cs.name,
        selected: String(cs.id) === selections,
      }))}
      onSelect={onSelect}
      isDisabled={isDisabled}
      placeholder={__('Select a source')}
      toggleWidth="65%"
      toggleProps={{ ouiaId: 'content-source-select', 'aria-label': 'content-source-select' }}
    />
  </div>
);

ContentSourceSelect.propTypes = {
  contentSources: PropTypes.arrayOf(PropTypes.shape({})),
  selections: PropTypes.string,
  onSelect: PropTypes.func,
  isDisabled: PropTypes.bool,
};

ContentSourceSelect.defaultProps = {
  contentSources: [],
  selections: null,
  onSelect: undefined,
  isDisabled: false,
};

const ContentSourceForm = ({
  handleSubmit,
  contentSources,
  handleContentSource,
  contentSourceId,
  showCVOnlyAlert,
  hostDetailsPath,
  hostEditPath,
  contentHosts,
  isLoading,
  hostsUpdated,
  showTemplate,
  assignments,
  onAssignmentsChange,
  organizationId,
}) => {
  const jobInvocationPath = useSelector(selectJobInvocationPath);
  const environmentPathResponse = useSelector(selectEnvironmentPaths);
  const envList = environmentPathResponse?.results?.map(path => path.environments).flat();
  const hostCount = contentHosts.length;

  const handleCSSelect = (_event, selection) => {
    handleContentSource(typeof selection === 'number' ? selection.toString() : selection);
  };

  const formIsValid = () => (
    !!contentSourceId &&
    assignments.length > 0 &&
    assignments.every(a => a.contentView && a.selectedEnv?.length > 0) &&
    hostCount !== 0
  );
  const contentSourcesIsDisabled = (isLoading || contentSources.length === 0 ||
    hostCount === 0);

  const isAssignmentComplete = a => a.contentView && a.selectedEnv?.length > 0;
  const completeAssignmentCount = assignments.filter(isAssignmentComplete).length;

  return (
    <Form
      onSubmit={e => handleSubmit(e)}
      className="content_source_form"
      isHorizontal
    >
      <Grid hasGutter className="margin-top-16">
        {(hostCount === 0 && !isLoading) && (

        <GridItem span={7}>
          <Alert
            ouiaId="no-hosts-alert"
            variant="danger"
            className="margin-top-20"
            title={__('No hosts found')}
          />
        </GridItem>
        )}
      </Grid>
      <ContentSourceSelect
        contentSources={contentSources}
        selections={contentSourceId}
        onSelect={handleCSSelect}
        isDisabled={contentSourcesIsDisabled || hostsUpdated}
      />
      {envList?.some(env => env?.content_source?.environment_is_associated === false) &&
        <Alert
          ouiaId="disabled-environments-alert"
          variant="info"
          isInline
          title={__('Some lifecycle environments are disabled because they are not associated with the selected content source.')}
          style={{ marginBottom: '1rem' }}
        >
          <FormattedMessage
            defaultMessage="To enable them, {editLink} to add the lifecycle environment, or select a different content source."
            id="disabled-environments-help-text"
            values={{
              editLink: (
                <a href={`/smart_proxies/${contentSourceId}/edit`}>
                  {__('edit the content source')}
                </a>
              ),
            }}
          />
        </Alert>
      }
      {contentSourceId && (
        <MultiCVEnvForm
          organizationId={organizationId}
          contentSourceId={contentSourceId}
          assignmentCount={completeAssignmentCount}
          onAssignmentsChange={onAssignmentsChange}
          isLoading={isLoading || hostsUpdated}
        />
      )}
      {showCVOnlyAlert &&
        <Alert
          ouiaId="cv-only-alert"
          variant="info"
          className="margin-top-20"
          title={__('Host content source will remain the same. Click Save below to update the host\'s content view environments.')}
        />
      }
      {!showCVOnlyAlert &&
      <Content
        component="p"
        ouiaId="ccs-options-description"
      >
        <FormattedMessage
          defaultMessage={__('After configuring Foreman, configuration must also be updated on {hosts}. Choose one of the following options to update {hosts}:')}
          values={{
            hosts: (
              <FormattedMessage
                defaultMessage="{count, plural, one {{singular}} other {# {plural}}}"
                values={{
                  count: hostCount,
                  singular: __('the host'),
                  plural: __('hosts'),
                }}
                id="ccs-options-i18n"
              />
            ),
          }}
          id="ccs-options-description-i18n"
        />
      </Content>
      }
      <ActionGroup style={{ display: 'block' }}>
        {!showCVOnlyAlert &&
        <>
          <Button
            variant="primary"
            id="generate_btn"
            ouiaId="run-job-invocation-button"
            onClick={e => handleSubmit(e, { redirectTo: jobInvocationPath })}
            isDisabled={isLoading || !formIsValid() || hostsUpdated}
            isLoading={isLoading}
          >
            {__('Run job invocation')}
          </Button>
          <Button
            variant="secondary"
            id="generate_btn"
            ouiaId="update-source-button"
            onClick={showTemplate}
            isDisabled={isLoading || !formIsValid() || hostsUpdated}
            isLoading={isLoading}
          >
            {__('Update hosts manually')}
          </Button>
        </>
        }
        {showCVOnlyAlert &&
          <Button
            variant="primary"
            id="generate_btn"
            ouiaId="change-cv-button"
            onClick={e =>
              handleSubmit(e, {
                redirectTo: hostEditPath || hostDetailsPath,
                showSuccessToast: true,
              })
            }
            isDisabled={isLoading || !formIsValid() || hostsUpdated}
            isLoading={isLoading}
          >
            {__('Save')}
          </Button>
        }

      </ActionGroup>
    </Form>);
};

ContentSourceForm.propTypes = {
  handleSubmit: PropTypes.func.isRequired,
  contentSources: PropTypes.arrayOf(PropTypes.shape({})),
  handleContentSource: PropTypes.func.isRequired,
  contentSourceId: PropTypes.string,
  showCVOnlyAlert: PropTypes.bool,
  hostDetailsPath: PropTypes.string.isRequired,
  hostEditPath: PropTypes.string.isRequired,
  contentHosts: PropTypes.arrayOf(PropTypes.shape({})),
  isLoading: PropTypes.bool,
  hostsUpdated: PropTypes.bool,
  showTemplate: PropTypes.func.isRequired,
  assignments: PropTypes.arrayOf(PropTypes.shape({})),
  onAssignmentsChange: PropTypes.func.isRequired,
  organizationId: PropTypes.number,
};

ContentSourceForm.defaultProps = {
  contentSources: [],
  contentSourceId: '',
  showCVOnlyAlert: false,
  contentHosts: [],
  isLoading: false,
  hostsUpdated: false,
  assignments: [],
  organizationId: null,
};

export default ContentSourceForm;
